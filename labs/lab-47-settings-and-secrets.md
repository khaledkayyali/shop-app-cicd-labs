# Lab 47: Settings and secrets

**Session 17 · 35 minutes · GitHub Codespaces**

**Goal:** take the shop's settings out of the Deployment. Normal settings go into a **ConfigMap**, passwords into a **Secret**, and you learn which of the two may live in Git, and when a running Pod notices a change.

**Words you will need:** ConfigMap · Secret · `envFrom` · `secretKeyRef` · base64 · encoding / encryption · `rollout restart`

```text
 k8s/config.yaml   ──► ConfigMap shop-config ──┐
 (in Git)                                      ├──► environment variables ──► shop-web Pod
 db-secret.env     ──► Secret shop-db ─────────┘
 (never in Git)
```

Open your codespace on `shop-app` and log in to Docker Hub. Nothing in this lab uses AWS.

## Step 1: The shop from last time (10 minutes, start it during the check-in)

Homework 16 changed some files, so check two things first. In `k8s/web-service.yaml` the `selector` must have **only** `app: shop-web` (delete the `color` line). `k8s/reviews-deployment.yaml` has **1** replica.

```bash
kind create cluster --config k8s/kind-config.yaml
kubectl apply -f k8s/namespace.yaml
kubectl config set-context --current --namespace=shop
kubectl apply -f k8s/reviews-deployment.yaml -f k8s/reviews-service.yaml -f k8s/web-service.yaml
helm repo add traefik https://traefik.github.io/charts
helm repo update
helm upgrade --install traefik traefik/traefik --version 43.4.0 \
  --namespace traefik --create-namespace --values k8s/traefik-values.yaml --wait
kubectl apply -f k8s/ingress.yaml
```

If a cluster named `shop` still exists, run `kind delete cluster --name shop` first. We did not start shop-web yet: it gets a new file today.

## Step 2: A ConfigMap (5 minutes)

Until now `STORE_NAME` and `REVIEWS_URL` were written inside the Deployment. Create `k8s/config.yaml`:

```yaml
# Lab 47: the shop's settings, in one place, outside the Deployment. No passwords here.
apiVersion: v1
kind: ConfigMap
metadata:
  name: shop-config
  namespace: shop
  labels:
    part-of: shop-app
data:                       # every value is text, so numbers and on/off need quotes
  STORE_NAME: "Shop App on Kubernetes"
  CURRENCY: "ILS"
  REVIEWS_URL: "http://reviews:8001"
```

```bash
kubectl apply -f k8s/config.yaml
kubectl describe configmap shop-config
```

It is only a list of names and values. This file goes to Git like every other manifest.

## Step 3: A Secret, without writing it in Git (8 minutes)

The database of Lab 48 needs a user and two passwords. First make sure the file can **never** reach Git or an image. Add this line to `.gitignore` if it is not there:

```text
*.env
```

And these three lines to `.dockerignore`, because `COPY . .` in your Dockerfile takes everything that is not listed:

```text
**/*.env
k8s/
certs/
```

Create the file with random passwords, and ask Git what it thinks of it:

```bash
cat > k8s/db-secret.env <<EOF
DB_USER=shop
DB_PASSWORD=$(openssl rand -hex 12)
DB_ROOT_PASSWORD=$(openssl rand -hex 12)
EOF
git check-ignore -v k8s/db-secret.env
```

The answer must name a line of your `.gitignore`. No answer means Git would take the file: stop and fix `.gitignore`.

```bash
kubectl create secret generic shop-db --from-env-file=k8s/db-secret.env
kubectl describe secret shop-db
```

`describe` shows only sizes, such as `DB_PASSWORD: 24 bytes`. Is it safe now? Try this:

```bash
kubectl get secret shop-db -o yaml
kubectl get secret shop-db -o jsonpath='{.data.DB_PASSWORD}' | base64 -d; echo
```

There is your password. **base64 is a way to write bytes as text, not encryption.** Everyone who may read Secrets in this namespace can read it.

**Question 129:** what is the difference between a ConfigMap and a Secret, if base64 protects nothing? Name two things that really protect a Secret in a company's cluster.

## Step 4: Give both to the Pods (6 minutes)

Replace `k8s/web-deployment.yaml`:

```yaml
# shop-web: settings from a ConfigMap, the database user and password from a Secret.
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-web
  namespace: shop
  labels:
    app: shop-web
    part-of: shop-app
spec:
  replicas: 2
  selector:
    matchLabels:
      app: shop-web
  template:
    metadata:
      labels:
        app: shop-web
        part-of: shop-app
    spec:
      containers:
        - name: web
          image: <dockerhub-user>/shop-web:3.1
          ports:
            - containerPort: 8000
          envFrom:
            - configMapRef:
                name: shop-config      # every key becomes an environment variable
          env:
            - name: DB_USER
              valueFrom:
                secretKeyRef:
                  name: shop-db        # the Secret
                  key: DB_USER         # one key inside it
            - name: DB_PASSWORD
              valueFrom:
                secretKeyRef:
                  name: shop-db
                  key: DB_PASSWORD
```

`envFrom` takes **all** keys of the ConfigMap. `secretKeyRef` takes **one** key of the Secret: shop-web never needs the root password, so it does not get it.

```bash
kubectl apply -f k8s/web-deployment.yaml
kubectl rollout status deployment/shop-web
kubectl exec deployment/shop-web -- printenv STORE_NAME REVIEWS_URL DB_USER
curl -s localhost:8080 | grep -o 'Welcome to [^<]*'
```

**Question 130:** a colleague puts the Secret as YAML into the public repository: "it is encoded, nobody can read it". What do you answer, and what must happen to that password now, even if the file is deleted from Git one minute later?

## Step 5: Change a setting (6 minutes)

In `k8s/config.yaml` change `STORE_NAME` to a name of your own. Then:

```bash
kubectl apply -f k8s/config.yaml
kubectl get configmap shop-config -o jsonpath='{.data.STORE_NAME}'; echo
curl -s localhost:8080 | grep -o 'Welcome to [^<]*'
```

The ConfigMap is new, the page is old. A program reads its environment variables once, when it **starts**. So start new Pods:

```bash
kubectl rollout restart deployment/shop-web
kubectl rollout status deployment/shop-web
curl -s localhost:8080 | grep -o 'Welcome to [^<]*'
```

(A ConfigMap mounted as a **file** is different: the file in the Pod is updated after about a minute. The program must still read it again.)

**Question 131:** (a) Why did the page keep the old name after `kubectl apply`? (b) This file now holds every setting of the shop. What do you gain, compared with Session 14's `.env` and Compose, when a second environment like `staging` appears?

Keep the cluster running for Lab 48.

## Common problems

| Message | What to do |
|---|---|
| `CreateContainerConfigError` | the Secret, the ConfigMap or one key does not exist: `kubectl describe pod <name>` names it |
| `secrets "shop-db" already exists` | `kubectl delete secret shop-db`, then create it again |
| the Secret landed in `default` | your default namespace is not `shop`: repeat `kubectl config set-context --current --namespace=shop` |
| `404 page not found` on 8080 | `kubectl apply -f k8s/ingress.yaml` |
| `503` or `no available server` | the `color` line is still in `k8s/web-service.yaml` |
| `cannot unmarshal number into Go struct field ConfigMap.data` | a value without quotes: every value in a ConfigMap is text |

## Done when

The shop takes its name from the ConfigMap, `git status` does not show `k8s/db-secret.env`, and you can answer Questions 129 to 131.

## Submit in Google Classroom

Your answers to Questions 129 to 131 and the output of `git check-ignore -v k8s/db-secret.env`. **Do not submit your passwords.**

---

Previous: [Homework 16](homework-16.md) · Next: [Lab 48](lab-48-a-database-that-remembers.md) · [All labs](../README.md)
