#!/bin/bash
set -e

DOCKER_USER="${1:-$DOCKER_USER}"
if [ -z "$DOCKER_USER" ]; then
  echo "Usage: ./update-backend-sqlite.sh <YOUR_DOCKERHUB_USERNAME>"
  exit 1
fi

SERVICES=(
  "patient-service|patient|8001|patients|[{\"id\":\"P101\",\"name\":\"Arjun\",\"issue\":\"Fever\"},{\"id\":\"P102\",\"name\":\"Priya\",\"issue\":\"Checkup\"}]"
  "doctor-service|doctor|8002|doctors|[{\"id\":\"D201\",\"name\":\"Dr. Rao\",\"specialization\":\"Cardiology\"},{\"id\":\"D202\",\"name\":\"Dr. Nair\",\"specialization\":\"Pediatrics\"}]"
  "appointment-service|appointment|8003|appointments|[{\"id\":\"A301\",\"patient\":\"Arjun\",\"doctor\":\"Dr. Rao\",\"date\":\"2026-12-18\"}]"
  "billing-service|billing|8004|billing|[{\"id\":\"B401\",\"patient\":\"Arjun\",\"amount_inr\":\"1500\",\"status\":\"Paid\"}]"
  "pharmacy-service|pharmacy|8005|pharmacy|[{\"id\":\"M501\",\"medicine\":\"Paracetamol\",\"stock\":\"120\"},{\"id\":\"M502\",\"medicine\":\"Amoxicillin\",\"stock\":\"80\"}]"
  "lab-service|lab|8006|labs|[{\"id\":\"L601\",\"test\":\"CBC Blood Test\",\"status\":\"Completed\"}]"
  "room-service|room|8007|rooms|[{\"id\":\"R101\",\"type\":\"General\",\"available\":\"Yes\"},{\"id\":\"R205\",\"type\":\"ICU\",\"available\":\"No\"}]"
  "staff-service|staff|8008|staff|[{\"id\":\"S801\",\"name\":\"Kiran\",\"role\":\"Nurse\"},{\"id\":\"S802\",\"name\":\"Meera\",\"role\":\"Technician\"}]"
  "inventory-service|inventory|8009|inventory|[{\"id\":\"I901\",\"item\":\"Surgical Masks\",\"quantity\":\"500\"},{\"id\":\"I902\",\"item\":\"IV Drips\",\"quantity\":\"140\"}]"
  "ambulance-service|ambulance|8010|ambulances|[{\"id\":\"AMB1\",\"vehicle\":\"KA-01-AB-1234\",\"status\":\"Available\"},{\"id\":\"AMB2\",\"vehicle\":\"KA-01-CD-5678\",\"status\":\"On Duty\"}]"
)

for entry in "${SERVICES[@]}"; do
  IFS='|' read -r NAME SHORT PORT PATH_NAME SAMPLE <<< "$entry"

  cat << PY > "$NAME/main.py"
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import sqlite3, json, os, uuid

app = FastAPI(title="$NAME")
os.makedirs("/data", exist_ok=True)
DB_PATH = "/data/${SHORT}.db"
SEED_DATA = json.loads('''$SAMPLE''')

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
@app.get("/$PATH_NAME")
def get_items():
    conn = get_db()
    rows = conn.execute("SELECT payload FROM records").fetchall()
    conn.close()
    items = [json.loads(r["payload"]) for r in rows]
    return {
        "service": "$NAME",
        "port": $PORT,
        "path": "/$PATH_NAME",
        "status": "UP",
        "data": items
    }

@app.post("/$PATH_NAME")
def create_item(body: RecordInput):
    item = dict(body.data)
    rec_id = str(item.get("id") or uuid.uuid4().hex[:6].upper())
    item["id"] = rec_id
    conn = get_db()
    conn.execute("INSERT OR REPLACE INTO records (id, payload) VALUES (?, ?)", (rec_id, json.dumps(item)))
    conn.commit()
    conn.close()
    return {"message": "Created", "item": item}

@app.delete("/$PATH_NAME/{item_id}")
def delete_item(item_id: str):
    conn = get_db()
    cur = conn.execute("DELETE FROM records WHERE id = ?", (item_id,))
    conn.commit()
    conn.close()
    if cur.rowcount == 0:
        raise HTTPException(status_code=404, detail="Record not found")
    return {"message": "Deleted", "id": item_id}
PY

  cat << DEP > "k8s/deployments/${SHORT}-deployment.yaml"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $NAME
  labels:
    app: $NAME
spec:
  replicas: 1
  selector:
    matchLabels:
      app: $NAME
  template:
    metadata:
      labels:
        app: $NAME
    spec:
      containers:
        - name: $NAME
          image: ${DOCKER_USER}/${NAME}:v2
          imagePullPolicy: Always
          ports:
            - containerPort: $PORT
          volumeMounts:
            - name: sqlite-storage
              mountPath: /data
          resources:
            requests:
              memory: "64Mi"
              cpu: "50m"
            limits:
              memory: "128Mi"
              cpu: "150m"
      volumes:
        - name: sqlite-storage
          persistentVolumeClaim:
            claimName: hospital-sqlite-pvc
DEP
done

cat << 'PVC' > k8s/pvc.yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: hospital-sqlite-pvc
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 1Gi
PVC

echo "Updated all 10 backends to SQLite (v2) with GET, POST, DELETE!"
