# Lab 48: A database that remembers

**Session 17 · 40 minutes · GitHub Codespaces**

**Goal:** run MySQL in the cluster with a **volume** that lives longer than its Pod, connect the shop to it, and then delete the database Pod to prove that nothing is lost. At the end the reviews stop disappearing too.

**Words you will need:** PersistentVolumeClaim (PVC) · PersistentVolume (PV) · StorageClass · `WaitForFirstConsumer` · ReadWriteOnce · `Recreate` · mounting a ConfigMap as a file

```text
  Pod mysql ──uses──► PVC mysql-data ──bound to──► PV pvc-8a1c… ──is──► a disk
  (comes and goes)    ("I need 1 Gi")              (made by the StorageClass)
```

Start from the end of Lab 47: the Secret `shop-db` and the ConfigMap `shop-config` exist.

## Step 1: Ask for space (5 minutes)

Create `k8s/storage.yaml`:

```yaml
# Lab 48: two requests for disk space that live longer than any Pod.
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mysql-data
  namespace: shop
  labels:
    part-of: shop-app
spec:
  accessModes:
    - ReadWriteOnce         # one node at a time
  resources:
    requests:
      storage: 1Gi
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: reviews-data
  namespace: shop
  labels:
    part-of: shop-app
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 100Mi
```

```bash
kubectl apply -f k8s/storage.yaml
kubectl get pvc
kubectl describe pvc mysql-data | tail -5
kubectl get storageclass
```

Both claims are `Pending`, and the event says `waiting for first consumer to be created before binding`. That is not an error: kind's StorageClass is called `standard`, and it creates the disk only when a Pod wants it, on the node where that Pod runs.

On AWS the same file would create an EBS volume. Only the StorageClass is different.

## Step 2: `init.sql` as a ConfigMap (4 minutes)

You have `db/init.sql` since Lab 36. If not, create it:

```sql
-- Runs once, the first time the database starts with an empty volume.
CREATE TABLE IF NOT EXISTS products (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price DECIMAL(8, 2) NOT NULL
);

INSERT INTO products (name, price) VALUES
    ('Coffee mug', 35.00),
    ('Notebook', 22.50),
    ('Backpack', 110.00);
```

Let kubectl write the manifest for you, then look at it:

```bash
kubectl create configmap db-init --from-file=db/init.sql --dry-run=client -o yaml > k8s/db-init.yaml
cat k8s/db-init.yaml
kubectl apply -f k8s/db-init.yaml
```

One key, `init.sql`, and the whole file is its value. Remember this trick: `--dry-run=client -o yaml` writes YAML without changing the cluster.

## Step 3: MySQL (9 minutes)

MySQL reads the database's name from our ConfigMap. Add two lines at the end of `data:` in `k8s/config.yaml`:

```yaml
  DB_HOST: "db"             # the name of the MySQL Service
  DB_NAME: "shop"
```

Create `k8s/mysql.yaml`. Read it from the bottom up: the volumes, where they are mounted, then the settings.

```yaml
# Lab 48: MySQL with a volume, and a Service called "db".
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mysql
  namespace: shop
  labels:
    app: mysql
    part-of: shop-app
spec:
  replicas: 1               # one writer, one volume: never scale this up
  strategy:
    type: Recreate          # stop the old Pod before starting the new one
  selector:
    matchLabels:
      app: mysql
  template:
    metadata:
      labels:
        app: mysql
        part-of: shop-app
    spec:
      containers:
        - name: mysql
          image: mysql:8.4
          ports:
            - containerPort: 3306
          env:              # read only once, when the volume is empty
            - name: MYSQL_DATABASE
              valueFrom:
                configMapKeyRef:
                  name: shop-config
                  key: DB_NAME
            - name: MYSQL_USER
              valueFrom:
                secretKeyRef:
                  name: shop-db
                  key: DB_USER
            - name: MYSQL_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: shop-db
                  key: DB_PASSWORD
            - name: MYSQL_ROOT_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: shop-db
                  key: DB_ROOT_PASSWORD
          volumeMounts:
            - name: data
              mountPath: /var/lib/mysql                  # where MySQL keeps its files
            - name: init
              mountPath: /docker-entrypoint-initdb.d     # init.sql, from a ConfigMap
      volumes:
        - name: data
          persistentVolumeClaim:
            claimName: mysql-data
        - name: init
          configMap:
            name: db-init
---
apiVersion: v1
kind: Service
metadata:
  name: db                  # DB_HOST in the ConfigMap
  namespace: shop
  labels:
    part-of: shop-app
spec:
  selector:
    app: mysql
  ports:
    - port: 3306
```

```bash
kubectl apply -f k8s/config.yaml -f k8s/mysql.yaml
kubectl get pvc
kubectl logs deployment/mysql -f
```

Downloading the image takes a minute or two. Wait for the **second** `ready for connections` (the first is MySQL's own preparation), then stop the log with **Ctrl+C**. `mysql-data` is now `Bound`; `reviews-data` still waits.

**Question 132:** in one sentence each: what is a PVC, a PV and a StorageClass? Who created the PV here, and why were the claims `Pending` before this step?

## Step 4: Connect the shop (5 minutes)

shop-web still runs with the settings from its start. You know the reason from Lab 47:

```bash
kubectl rollout restart deployment/shop-web
kubectl rollout status deployment/shop-web
curl -s localhost:8080 | grep -o 'Products ([0-9]*)'
```

`Products (3)`. The shop on port 8080 has its products again, for the first time on Kubernetes.

## Step 5: Kill the database (8 minutes)

Add a product that is **not** in `init.sql`:

```bash
kubectl exec deployment/mysql -- sh -c \
  'mysql -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" "$MYSQL_DATABASE" -e "INSERT INTO products (name, price) VALUES (\"Survivor\", 1.00); SELECT * FROM products;"'
```

(The warning about a password on the command line is normal here.) Now delete the Pod, as a crash would:

```bash
kubectl delete pod -l app=mysql
curl -s localhost:8080 | grep -o 'Database error[^<]*'
kubectl get pods -l app=mysql
```

For some seconds the shop says *Database error*. Then ask again:

```bash
curl -s localhost:8080 | grep -o 'Products ([0-9]*)'
curl -s localhost:8080 | grep -o 'Survivor[^<]*'
```

`Products (4)`, with the Survivor. A new Pod, a new container, the same data. Where is it?

```bash
kubectl get pv
kubectl get pod -l app=mysql -o wide
docker exec shop-worker ls /var/local-path-provisioner
docker exec shop-worker2 ls /var/local-path-provisioner
```

A folder on **one** node (the other node may answer `No such file or directory`). The Pod will always return to that node, because its disk is there.

**Question 133:** the data survived a deleted Pod. Name three things it would **not** survive on this cluster. (Look at the RECLAIM POLICY column of `kubectl get pv`.) Which of them would an EBS volume on AWS survive?

## Step 6: The reviews remember too (7 minutes)

Replace `k8s/reviews-deployment.yaml`:

```yaml
# Lab 48: the reviews service, with its SQLite file on a volume.
apiVersion: apps/v1
kind: Deployment
metadata:
  name: reviews
  namespace: shop
  labels:
    app: reviews
    part-of: shop-app
spec:
  replicas: 1
  strategy:
    type: Recreate
  selector:
    matchLabels:
      app: reviews
  template:
    metadata:
      labels:
        app: reviews
        part-of: shop-app
    spec:
      securityContext:
        fsGroup: 10001      # the image runs as user 10001: let that group write to the volume
      containers:
        - name: reviews
          image: <dockerhub-user>/shop-reviews:1.0
          ports:
            - containerPort: 8001
          volumeMounts:
            - name: data
              mountPath: /data
      volumes:
        - name: data
          persistentVolumeClaim:
            claimName: reviews-data
```

```bash
kubectl apply -f k8s/reviews-deployment.yaml
kubectl rollout status deployment/reviews
curl -s -X POST localhost:8080/api/reviews \
  -H "Content-Type: application/json" \
  -d '{"product": "Backpack", "stars": 5, "text": "I am still here"}'
kubectl delete pod -l app=reviews
kubectl rollout status deployment/reviews
curl -s localhost:8080/api/reviews
```

The review is still there. The problem that started in Homework 15 is solved.

**Question 134:** both Deployments have `replicas: 1` and `strategy: Recreate`. (a) What could happen to the data if two MySQL Pods wrote to the same files? (b) What does `Recreate` cost during an update, compared with the rolling update of shop-web?

## Step 7: Save your work (2 minutes)

```bash
git add .gitignore .dockerignore k8s/
git status
git commit -m "Settings, a Secret outside Git, and MySQL with a volume"
git push
```

Read the list of `git status` before the commit: `db-secret.env` must **not** be there. Keep the cluster running for Lab 49.

## Common problems

| Message | What to do |
|---|---|
| MySQL Pod stays `Pending` | `kubectl describe pod -l app=mysql`: usually the PVC's name is wrong |
| `CreateContainerConfigError` | `DB_NAME` is not in the ConfigMap yet: apply `k8s/config.yaml` |
| `Access denied for user 'shop'` | the volume was prepared with an older password. MySQL reads `MYSQL_PASSWORD` only when the volume is empty: `kubectl delete deployment mysql`, `kubectl delete pvc mysql-data`, then apply `storage.yaml` and `mysql.yaml` again |
| `Products (0)` or `Table 'shop.products' doesn't exist` | `init.sql` was missing at the first start: repair as in the line above |
| `Database error: Can't connect to MySQL server on 'db'` | MySQL is not ready yet, or the Service is not called `db` |
| `kubectl delete pvc` waits forever | a Pod still uses the claim: delete the Deployment first |

## Done when

The shop shows its products, the Survivor and a review survive a deleted Pod, and you can answer Questions 132 to 134.

## Submit in Google Classroom

Your answers to Questions 132 to 134 and the output of `kubectl get pvc,pv`.

---

Previous: [Lab 47](lab-47-settings-and-secrets.md) · Next: [Lab 49](lab-49-https-and-the-new-door.md) · [All labs](../README.md)
