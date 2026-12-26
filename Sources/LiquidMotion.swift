import Foundation
import CoreGraphics
struct LiquidPose {
    let rect:CGRect; let radius:CGFloat; let points:[CGPoint]; let mix:CGFloat; let fluid:CGFloat
    let cardAlpha:CGFloat;let orbAlpha:CGFloat;let phase:String
    var center:CGPoint{CGPoint(x:rect.midX,y:rect.midY)}
    static func canonical(_ r:CGRect, radius:CGFloat, expanded:Bool)->Self{
        Self(rect:r,radius:radius,points:LiquidMotion.contour(r,radius),mix:expanded ? 1:0,fluid:0,cardAlpha:expanded ? 1:0,orbAlpha:expanded ? 0:1,phase:"rest")
    }
    func withContent(_ card:CGFloat,_ orb:CGFloat,_ phase:String)->Self{
        Self(rect:rect,radius:radius,points:points,mix:mix,fluid:fluid,cardAlpha:card,orbAlpha:orb,phase:phase)
    }
}
struct LiquidMotion {
    static let count=96
    let start:LiquidPose; let target:LiquidPose; let opening:Bool; let duration:Double
    let hideDuration:Double;let shapeDuration:Double;let revealDuration:Double;let sameGeometry:Bool
    init(from:LiquidPose,to:LiquidPose,opening:Bool,reduceMotion:Bool){
        self.start=from;self.target=to;self.opening=opening
        let dist=hypot(to.center.x-from.center.x,to.center.y-from.center.y)
        sameGeometry=from.points.elementsEqual(to.points,by:{abs($0.x-$1.x)<1e-7 && abs($0.y-$1.y)<1e-7})
        hideDuration=sameGeometry ? 0 : Double(max(from.cardAlpha*0.070,from.orbAlpha*0.030))
        shapeDuration=sameGeometry ? 0 : (opening ? 0.220 : 0.230)*max(0.4,Double(max(abs(from.mix-to.mix),min(1,dist/260))))
        revealDuration=opening ? 0.080:0.030
        duration=reduceMotion ? 0:hideDuration+shapeDuration+revealDuration
    }
    static func clamp(_ x:CGFloat,_ a:CGFloat=0,_ b:CGFloat=1)->CGFloat{max(a,min(b,x))}
    static func lerp(_ a:CGFloat,_ b:CGFloat,_ t:CGFloat)->CGFloat{a+(b-a)*t}
    static func smooth(_ t:CGFloat)->CGFloat{
        let p=clamp(t);return p*p*p*(10+p*(-15+6*p))
    }
    static func ease(_ t:CGFloat,opening:Bool)->CGFloat{
        let a=smooth(t)
        return opening ? a+0.12*a*(1-a):a-0.10*a*(1-a)
    }
    static func contour(_ frame:CGRect,_ rad:CGFloat)->[CGPoint]{
        (0..<count).map{i in
            let theta=2*CGFloat.pi*CGFloat(i)/CGFloat(count),c=cos(theta),s=sin(theta)
            let cx=abs(c),cy=abs(s),w=frame.width/2,h=frame.height/2,r=min(rad,min(w,h))
            let atX=w/max(cx,0.0000000001),atY=h/max(cy,0.0000000001)
            let t:CGFloat
            if atX*cy<=h-r {t=atX}
            else if atY*cx<=w-r {t=atY}
            else{
                let a=w-r,b=h-r,d=a*cx+b*cy
                t=d+sqrt(max(0,d*d-a*a-b*b+r*r))
            }
            return CGPoint(x:frame.midX+t*c,y:frame.midY+t*s)
        }
    }
    func sample(_ elapsed:Double)->LiquidPose{
        if duration==0 || elapsed>=duration{return target}
        if elapsed<=0{return start}
        if elapsed<hideDuration {
            let t=Self.smooth(CGFloat(elapsed/hideDuration))
            return start.withContent(start.cardAlpha*(1-t),start.orbAlpha*(1-t),"hide")
        }
        if elapsed<hideDuration+shapeDuration {
            return sampleGeometry(elapsed-hideDuration).withContent(0,0,"shape")
        }
        let t=Self.smooth(CGFloat((elapsed-hideDuration-shapeDuration)/revealDuration))
        return target.withContent(Self.lerp(sameGeometry ? start.cardAlpha:0,target.cardAlpha,t),Self.lerp(sameGeometry ? start.orbAlpha:0,target.orbAlpha,t),"reveal")
    }
    private func sampleGeometry(_ elapsed:Double)->LiquidPose{
        if shapeDuration==0 || elapsed>=shapeDuration{return target}
        if elapsed<=0{return start}
        let u=Self.ease(CGFloat(elapsed/shapeDuration),opening:opening)
        let fluid=pow(sin(.pi*u),2)
        let dx=target.center.x-start.center.x,dy=target.center.y-start.center.y,L=hypot(dx,dy)
        let ux=L>1 ? dx/L:0,uy=L>1 ? dy/L:1,px = -uy,py=ux
        let amplitude=min(24,L*0.12)*(opening ? -0.8:1),bend=amplitude*fluid
        func mix(_ a:CGFloat,_ b:CGFloat)->CGFloat{Self.lerp(a,b,u)}
        let rawx=mix(start.center.x,target.center.x),rawy=mix(start.center.y,target.center.y)
        let cx=rawx+px*bend,cy=rawy+py*bend
        let w=mix(start.rect.width,target.rect.width),h=mix(start.rect.height,target.rect.height)
        let half=min(w,h)/2,r=Self.clamp(mix(start.radius,target.radius)+half*0.58*fluid,0,half)
        let startBase=Self.contour(start.rect,start.radius),targetBase=Self.contour(target.rect,target.radius)
        let body=Self.contour(CGRect(x:rawx-w/2,y:rawy-h/2,width:w,height:h),r)
        let maxAlong=max(1,abs(ux)*w/2+abs(uy)*h/2),strength=(opening ? 0.76:1.0)*fluid
        let points=(0..<Self.count).map{i -> CGPoint in
            let a=start.points[i],b=target.points[i],z=body[i]
            let x=z.x-rawx+mix(a.x-startBase[i].x,b.x-targetBase[i].x),y=z.y-rawy+mix(a.y-startBase[i].y,b.y-targetBase[i].y)
            let along=x*ux+y*uy,across=x*px+y*py,k=Self.clamp(along/maxAlong,-1,1)
            let tail=Self.clamp((1-k)/2),neck=1-strength*0.59*tail*tail,swell=1+strength*0.13*(1-tail)*sin(.pi*tail)
            let shifted=along*(1+strength*0.22*k)+strength*0.14*maxAlong*(1-k*k)
            return CGPoint(x:cx+ux*shifted+px*across*neck*swell,y:cy+uy*shifted+py*across*neck*swell)
        }
        return LiquidPose(rect:CGRect(x:cx-w/2,y:cy-h/2,width:w,height:h),radius:r,points:points,mix:mix(start.mix,target.mix),fluid:fluid,cardAlpha:0,orbAlpha:0,phase:"shape")
    }
    static func path(_ points:[CGPoint],origin:CGPoint)->CGPath{
        let n=points.count,path=CGMutablePath()
        func loc(_ p:CGPoint)->CGPoint{CGPoint(x:p.x-origin.x,y:p.y-origin.y)}
        path.move(to:loc(points[0]))
        for i in 0..<n{
            let a=points[(i+n-1)%n],b=points[i],c=points[(i+1)%n],e=points[(i+2)%n]
            path.addCurve(to:loc(c),control1:loc(CGPoint(x:b.x+(c.x-a.x)/6,y:b.y+(c.y-a.y)/6)),control2:loc(CGPoint(x:c.x-(e.x-b.x)/6,y:c.y-(e.y-b.y)/6)))
        };path.closeSubpath();return path
    }
}
