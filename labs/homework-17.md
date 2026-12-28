# Homework 17: A new password, a lost disk and four broken Pods

**Session 17 · about 3 hours · GitHub Codespaces · submit in Google Classroom**

| Part | What | Points |
|---|---|---|
| A | Labs 47 to 49 and Questions 129 to 137 | 15 |
| B | Change the database password without closing the shop (B1), back up and restore (B2) | 40 |
| C | Four broken manifests: find the cause, fix each | 20 |
| D | Five questions in your own words | 25 |
| Bonus | Send everybody from HTTP to HTTPS | +10 |

## Start: rebuild everything from files

You deleted the cluster at the end of Lab 49. Nothing in this homework uses AWS.

```bash
kind create cluster --config k8s/kind-config.yaml
kubectl apply -f k8s/namespace.yaml
kubectl config set-context --current --namespace=shop
kubectl create secret generic shop-db --from-env-file=k8s/db-secret.env
kubectl create secret tls shop-tls --cert=certs/shop.crt --key=certs/shop.key
kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.0/standard-install.yaml
helm upgrade --install traefik traefik/traefik --version 43.4.0 \
  --namespace traefik --create-namespace --values k8s/traefik-values.yaml --wait
kubectl apply -f k8s/config.yaml -f k8s/db-init.yaml -f k8s/storage.yaml -f k8s/mysql.yaml
kubectl rollout status deployment/mysql
kubectl apply -f k8s/reviews-deployment.yaml -f k8s/reviews-service.yaml
kubectl apply -f k8s/web-deployment.yaml -f k8s/web-service.yaml -f k8s/web-canary.yaml
kubectl apply -f k8s/gateway.yaml -f k8s/routes.yaml
curl -s localhost:8080 | grep -o 'Products ([0-9]*)'
```

In `k8s/routes.yaml` the weights should be `100` and `0`. MySQL needs a minute after `rollout status` before it answers. Two objects in this list could **not** be made from files in Git: which two, and what would you do if your codespace were deleted? (Two sentences, part of B2.)

## Part A: The labs (15 points)

Labs 47, 48 and 49 done and pushed, with your answers to Questions 129 to 137.

## Part B1: A new password (25 points)

The security team asks you to change the shop's database password every 90 days. The shop must stay open.

1. Start `./watch.sh` in a second terminal and leave it running.

2. **The wrong way, on purpose.** Put a new `DB_PASSWORD` in `k8s/db-secret.env` (keep a copy of the old one for a moment). Update the Secret and restart shop-web:

```bash
kubectl create secret generic shop-db --from-env-file=k8s/db-secret.env --dry-run=client -o yaml | kubectl apply -f -
kubectl rollout restart deployment/shop-web
```

   Look at `watch.sh` and at the page. Copy the error message. Then put the **old** password back in the same way, and wait until the shop is healthy.

3. **The right way.** MySQL 8 can accept two passwords for one user at the same time. Open MySQL as root:

```bash
kubectl exec -it deployment/mysql -- sh -c 'mysql -u root -p"$MYSQL_ROOT_PASSWORD"'
```

```sql
ALTER USER 'shop'@'%' IDENTIFIED BY '<new password>' RETAIN CURRENT PASSWORD;
```

   Now both passwords work. Put the new one in `k8s/db-secret.env`, update the Secret, restart shop-web and shop-web-canary, and check the page. Only then switch off the old one:

```sql
ALTER USER 'shop'@'%' DISCARD OLD PASSWORD;
```

Submit: the error message of the wrong way, the last line of `watch.sh` after the right way, and 4 to 6 sentences: why did a new Secret alone break the shop, why does the order of the steps matter, and why did MySQL not take the new password from its own environment variable? **Never submit a password.**

## Part B2: The lost disk (15 points)

1. Add a product of your own with `kubectl exec`, as in Lab 48 Step 5. Then make a backup:

```bash
mkdir -p backups
kubectl exec deployment/mysql -- sh -c 'exec mysqldump -u root -p"$MYSQL_ROOT_PASSWORD" --databases shop' > backups/shop.sql
grep -c "INSERT INTO" backups/shop.sql
```

2. Lose the disk:

```bash
kubectl delete deployment mysql
kubectl delete pvc mysql-data
kubectl get pv
kubectl apply -f k8s/storage.yaml -f k8s/mysql.yaml
```

   When MySQL answers again, look at the products. Which ones are there, and where did they come from?

3. Restore, and check the shop:

```bash
kubectl exec -i deployment/mysql -- sh -c 'exec mysql -u root -p"$MYSQL_ROOT_PASSWORD"' < backups/shop.sql
curl -s localhost:8080 | grep -o 'Products ([0-9]*)'
```

Submit: the number of products before the loss, after it and after the restore, your sentences from **Start**, and 2 or 3 sentences: a volume protects from what, a backup protects from what? Make sure `backups/` is in `.gitignore`.

## Part C: Four broken manifests (20 points, 5 each)

Create the four files under `k8s/broken17/` exactly as written and apply each one. For each: copy the symptom, name the command that showed you the cause, explain the cause, fix it and show it working.

`k8s/broken17/c1.yaml`:

```yaml
# Homework 17, case C1
apiVersion: v1
kind: Pod
metadata:
  name: c1
  namespace: shop
spec:
  containers:
    - name: web
      image: <dockerhub-user>/shop-web:3.1
      env:
        - name: DB_PASSWORD
          valueFrom:
            secretKeyRef:
              name: shop-db
              key: DB_PASS
```

`k8s/broken17/c2.yaml`:

```yaml
# Homework 17, case C2
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: c2-data
  namespace: shop
spec:
  storageClassName: fast-ssd
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 100Mi
---
apiVersion: v1
kind: Pod
metadata:
  name: c2
  namespace: shop
spec:
  containers:
    - name: reviews
      image: <dockerhub-user>/shop-reviews:1.0
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: c2-data
```

`k8s/broken17/c3.yaml` (the team wants the shop's settings as files next to the app):

```yaml
# Homework 17, case C3
apiVersion: v1
kind: Pod
metadata:
  name: c3
  namespace: shop
spec:
  containers:
    - name: web
      image: <dockerhub-user>/shop-web:3.1
      volumeMounts:
        - name: settings
          mountPath: /app
  volumes:
    - name: settings
      configMap:
        name: shop-config
```

`k8s/broken17/c4.yaml`, tested with `curl -s -w ' HTTP %{http_code}\n' -H "Host: c4.shop.local" localhost:8080/health`:

```yaml
# Homework 17, case C4
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: c4
  namespace: shop
spec:
  parentRefs:
    - name: shop-gateway
  hostnames:
    - c4.shop.local
  rules:
    - backendRefs:
        - name: reviews
          port: 80
```

Useful: `kubectl describe pod <name>`, `kubectl logs <name>`, `kubectl describe pvc <name>`, `kubectl describe httproute <name>`. A Pod's settings and a PVC's class cannot be changed after creation: delete the object, fix the file, apply again.

## Part D: Questions (25 points, 5 each)

1. Make a table with four rows: STORE_NAME, the database password, a TLS private key, `init.sql`. For each: ConfigMap or Secret, in Git or not, and why.
2. A teammate says: "Secrets are safe, Kubernetes encrypts them." Correct the sentence, and describe two ways teams keep Secrets out of a Git repository but still under control (search for: *Sealed Secrets*, *External Secrets Operator*, *SOPS*).
3. Trace a write: `INSERT` in MySQL reaches a file. Name every station from the Pod's folder `/var/lib/mysql` to the real disk, with these words: volumeMount, PVC, PV, StorageClass, node.
4. Should a company run its production database inside Kubernetes, or use RDS as in Session 8? Give two reasons for each side and your decision for a team of three people.
5. Compare Ingress and the Gateway API in four points. For each, say what you could do in Lab 49 that you could not do in Lab 46.

## Bonus: everybody to HTTPS (+10 points)

Create `k8s/redirect.yaml`:

```yaml
# Homework 17, bonus: everything that comes over HTTP is sent to HTTPS.
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: to-https
  namespace: shop
spec:
  parentRefs:
    - name: shop-gateway
      sectionName: http          # only the http listener
  rules:
    - filters:
        - type: RequestRedirect
          requestRedirect:
            scheme: https
            port: 8443
            statusCode: 301
```

In `k8s/routes.yaml`, attach the shop's own rules only to the other listener:

```yaml
  parentRefs:
    - name: shop-gateway
      sectionName: https
```

```bash
kubectl apply -f k8s/redirect.yaml -f k8s/routes.yaml
curl -sI localhost:8080 | grep -iE "^HTTP|^location"
curl -s --cacert certs/shop.crt --resolve shop.local:8443:127.0.0.1 https://shop.local:8443/health
```

Copy the outputs and explain: what does `301` tell a browser, why does `sectionName` appear twice, and what would happen if the shop's route stayed on both listeners? Afterwards remove `redirect.yaml` and the `sectionName` line, because `watch.sh` and the next labs use port 8080.

## Submit in Google Classroom

- Part A: answers to Questions 129 to 137
- Part B1: the error message, the last `watch.sh` line, your sentences
- Part B2: three numbers, your sentences
- Part C: symptom, command, cause and fix for C1 to C4
- Part D: your five answers
- Bonus: outputs and explanation

Push your `k8s/` files (not `k8s/broken17/`). Check `git status` for `.env`, `certs/` and `backups/` first. Then `kind delete cluster --name shop` and stop your codespace.

---

Previous: [Lab 49](lab-49-https-and-the-new-door.md) · [All labs](../README.md)
