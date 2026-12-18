from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import sqlite3, json, os, uuid

app = FastAPI(title="doctor-service")
os.makedirs("/data", exist_ok=True)
DB_PATH = "/data/doctor.db"
SEED_DATA = json.loads('''[{"id":"D201","name":"Dr. Rao","specialization":"Cardiology"},{"id":"D202","name":"Dr. Nair","specialization":"Pediatrics"}]''')

def get_db():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn

def init_db():
    conn = get_db()
    conn.execute("CREATE TABLE IF NOT EXISTS records (id TEXT PRIMARY KEY, payload TEXT NOT NULL)")
    count = conn.execute("SELECT COUNT(*) FROM records").fetchone()[0]
    if count == 0:
        for item in SEED_DATA:
            rec_id = str(item.get("id", uuid.uuid4().hex[:6].upper()))
            item["id"] = rec_id
            conn.execute("INSERT INTO records (id, payload) VALUES (?, ?)", (rec_id, json.dumps(item)))
    conn.commit()
    conn.close()

init_db()

class RecordInput(BaseModel):
    data: dict

@app.get("/")
@app.get("/doctors")
def get_items():
    conn = get_db()
    rows = conn.execute("SELECT payload FROM records").fetchall()
    conn.close()
    items = [json.loads(r["payload"]) for r in rows]
    return {
        "service": "doctor-service",
        "port": 8002,
        "path": "/doctors",
        "status": "UP",
        "data": items
    }

@app.post("/doctors")
def create_item(body: RecordInput):
    item = dict(body.data)
    rec_id = str(item.get("id") or uuid.uuid4().hex[:6].upper())
    item["id"] = rec_id
    conn = get_db()
    conn.execute("INSERT OR REPLACE INTO records (id, payload) VALUES (?, ?)", (rec_id, json.dumps(item)))
    conn.commit()
    conn.close()
    return {"message": "Created", "item": item}

@app.delete("/doctors/{item_id}")
def delete_item(item_id: str):
    conn = get_db()
    cur = conn.execute("DELETE FROM records WHERE id = ?", (item_id,))
    conn.commit()
    conn.close()
    if cur.rowcount == 0:
        raise HTTPException(status_code=404, detail="Record not found")
    return {"message": "Deleted", "id": item_id}
