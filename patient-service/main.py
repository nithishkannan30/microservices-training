from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import sqlite3, json, os, uuid

app = FastAPI(title="patient-service")
os.makedirs("/data", exist_ok=True)
DB_PATH = "/data/patient.db"
SEED_DATA = json.loads('''[{"id":"P101","name":"Arjun","issue":"Fever"},{"id":"P102","name":"Priya","issue":"Checkup"}]''')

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
@app.get("/patients")
def get_items():
    conn = get_db()
    rows = conn.execute("SELECT payload FROM records").fetchall()
    conn.close()
    items = [json.loads(r["payload"]) for r in rows]
    return {
        "service": "patient-service",
        "port": 8001,
        "path": "/patients",
        "status": "UP",
        "data": items
    }

@app.post("/patients")
def create_item(body: RecordInput):
    item = dict(body.data)
    rec_id = str(item.get("id") or uuid.uuid4().hex[:6].upper())
    item["id"] = rec_id
    conn = get_db()
    conn.execute("INSERT OR REPLACE INTO records (id, payload) VALUES (?, ?)", (rec_id, json.dumps(item)))
    conn.commit()
    conn.close()
    return {"message": "Created", "item": item}

@app.delete("/patients/{item_id}")
def delete_item(item_id: str):
    conn = get_db()
    cur = conn.execute("DELETE FROM records WHERE id = ?", (item_id,))
    conn.commit()
    conn.close()
    if cur.rowcount == 0:
        raise HTTPException(status_code=404, detail="Record not found")
    return {"message": "Deleted", "id": item_id}
