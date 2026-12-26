import sqlite3, tempfile, pathlib, json, datetime, os, uuid
root=pathlib.Path(tempfile.gettempdir())/('unified-candidate-fixture-'+str(uuid.uuid4()))
root.mkdir()
db=sqlite3.connect(root/'state_5.sqlite')
db.execute('CREATE TABLE threads(id TEXT,title TEXT,cwd TEXT,rollout_path TEXT,archived INTEGER,updated_at INTEGER)')
db.execute('CREATE TABLE thread_read_receipts(thread_id TEXT,first_unread_turn TEXT,last_published_turn TEXT,revision TEXT)')
now=datetime.datetime.now(datetime.timezone.utc)
def evt(t, turn):
    return json.dumps({'timestamp':now.isoformat(),'type':'event_msg','payload':{'type':t,'turn_id':turn}})
for i,(key,title,types) in enumerate([('fixture','已看完成任务', ['task_started','task_complete']), ('running','示例 · 正在检查代码',['task_started']),('done','示例 · 报告已完成',['task_started','task_complete']),('abort','示例 · 等待重新执行',['task_started','turn_aborted'])]):
    p=root/(key+'.jsonl')
    p.write_text('\n'.join(evt(t,key+'-turn') for t in types)+'\n')
    db.execute('INSERT INTO threads VALUES(?,?,?,?,0,?)',(key,title,'/synthetic',str(p),int(now.timestamp())-i))
db.execute("INSERT INTO thread_read_receipts VALUES('fixture',NULL,'fixture-turn','r1')")
db.execute("INSERT INTO thread_read_receipts VALUES('done','done-turn','done-turn','r1')")
db.commit();db.close()
print(root)
