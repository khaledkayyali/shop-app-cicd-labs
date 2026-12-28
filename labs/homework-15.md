# Homework 15: Two services in a namespace, four broken Pods and the API itself

**Session 15 · about 3 hours · GitHub Codespaces · submit in Google Classroom**

| Part | What | Points |
|---|---|---|
| A | Labs 41 to 43 and Questions 111 to 119 | 15 |
| B | reviews and shop-web as Deployments in their own namespace | 40 |
| C | Four broken manifests: find the cause, fix each | 20 |
| D | Five questions in your own words | 25 |
| Bonus | Talk to the Kubernetes API without kubectl's help | +10 |

Start a fresh cluster first (you deleted it at the end of Lab 43):

```bash
kind create cluster --config k8s/kind-config.yaml
kubectl get nodes
```

Nothing in this homework uses AWS. At the end: `kind delete cluster --name shop` and stop your codespace.

## Part A: The labs (15 points)

Labs 41, 42 and 43 done and pushed, with your answers to Questions 111 to 119.

## Part B1: The reviews service on Kubernetes (25 points)

1. Push the reviews image from Session 14 under your Docker Hub name (from the repository folder):

```bash
docker build -t <dockerhub-user>/shop-reviews:1.0 ./reviews
docker push <dockerhub-user>/shop-reviews:1.0
```

2. Create `k8s/namespace.yaml`:

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: shop
  labels:
    part-of: shop-app
```

3. Write `k8s/reviews-deployment.yaml` yourself, using `k8s/deployment.yaml` from Lab 43 as a model: name `reviews`, namespace `shop`, **2** replicas, label `app: reviews` (and `part-of: shop-app`), image `<dockerhub-user>/shop-reviews:1.0`, container port **8001**.

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/reviews-deployment.yaml
kubectl get pods -n shop -o wide
```

4. Talk to **each** Pod separately. Terminal 1:

```bash
kubectl port-forward -n shop pod/<first-reviews-pod> 8001:8001
```

Terminal 2:

```bash
curl -s -X POST localhost:8001/api/reviews -H "Content-Type: application/json" \
  -d '{"product": "Backpack", "stars": 5, "text": "Posted to the first Pod"}'
curl -s localhost:8001/api/reviews
```

Stop the port-forward, start one to the **second** Pod on port 8002 (`8002:8001`), and run `curl -s localhost:8002/api/reviews`.

5. Delete the first Pod (`kubectl delete pod -n shop <first-reviews-pod>`), port-forward to its replacement, and list the reviews again.

Copy all outputs, then explain in 3 to 5 sentences: why the second Pod did not have the review, why the replacement Pod lost it, and why that makes `reviews` a **stateful** service. What would fix it? (Sessions 17 and 19 do.)

## Part B2: Both services in one namespace (15 points)

1. Write `k8s/web-deployment.yaml`: shop-web in namespace `shop`, **2** replicas, labels `app: shop-web` and `part-of: shop-app`, image `<dockerhub-user>/shop-web:3.1`, port 8000, and two environment variables: `STORE_NAME` and `REVIEWS_URL` with the value `http://reviews:8001`.
2. Apply it, then show what belongs to shop-app with labels:

```bash
kubectl get pods -n shop -l part-of=shop-app -o wide
kubectl get deploy -n shop --show-labels
kubectl get pods -A -l part-of=shop-app
```

3. Port-forward to the web Deployment (`kubectl port-forward -n shop deployment/shop-web 8000:8000`) and open the page.

The page still says *Reviews are not available right now*, although reviews runs in the same namespace. In 2 or 3 sentences: why can shop-web not find `reviews` by that name yet? (Hint: in Compose the name came from the service; what is missing here? Session 16 adds it.)

## Part C: Four broken manifests (20 points, 5 each)

Create the four files under `k8s/broken/` exactly as written (replace `<dockerhub-user>` in C2). For each one: `kubectl apply -f`, copy the symptom (STATUS, the key event line or the error), explain the cause, fix the file, show it working (or, for C3, explain the fix).

`k8s/broken/c1.yaml`:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: c1
spec:
  containers:
    - name: web
      image: nginx:1.27-alpin
```

`k8s/broken/c2.yaml`:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: c2
spec:
  containers:
    - name: web
      image: <dockerhub-user>/shop-web:3.1
      command: ["python", "app.py"]
```

`k8s/broken/c3.yaml`:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: c3
spec:
  containers:
    - name: web
      image: nginx:1.27-alpine
      resources:
        requests:
          cpu: "64"
          memory: 128Mi
```

`k8s/broken/c4.yaml`:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: c4
spec:
  replicas: 2
  selector:
    matchLabels:
      app: c4
  template:
    metadata:
      labels:
        app: c-four
    spec:
      containers:
        - name: web
          image: nginx:1.27-alpine
```

Useful: `kubectl get pods`, `kubectl describe pod <name>`, `kubectl logs <name>`, `kubectl logs <name> --previous`, `kubectl get events --sort-by=.lastTimestamp`. Delete each broken object when you are done.

## Part D: Questions (25 points, 5 each)

1. List the parts of the **control plane** and the parts that run on **every node**. For each, one sentence on its job.
2. Why is **etcd** the most important thing to back up in a cluster? What would you lose without it?
3. **Imperative** (`kubectl run`, `kubectl scale`) or **declarative** (`kubectl apply -f`): what is the difference, and why do teams keep YAML files in Git?
4. Container, Pod, ReplicaSet, Deployment: what is each, and who creates whom?
5. In Session 13 we listed what Compose cannot do on one machine. Which of those did you see Kubernetes do in Lab 43, and which are still missing?

## Bonus: the API behind kubectl (+10 points)

Every `kubectl` command is an HTTP request to the API server. Make some yourself. Terminal 1:

```bash
kubectl proxy --port=8081
```

Terminal 2:

```bash
curl -s localhost:8081/api/v1/namespaces/shop/pods | jq -r '.items[].metadata.name'
curl -s localhost:8081/apis/apps/v1/namespaces/shop/deployments/shop-web | jq '.spec.replicas, .status.readyReplicas'
curl -s "localhost:8081/readyz?verbose" | tail -5
```

Copy the outputs and explain: what `kubectl proxy` does, why `deployments` is under `/apis/apps/v1` but `pods` under `/api/v1`, and what `readyz` checks.

## Submit in Google Classroom

- Part A: answers to Questions 111 to 119
- Part B1: outputs from steps 3 to 5 and your explanation
- Part B2: your `web-deployment.yaml`, the label outputs and your explanation
- Part C: symptom, cause and fix for C1 to C4
- Part D: your five answers
- Bonus: outputs and explanation

Push `k8s/namespace.yaml`, `k8s/reviews-deployment.yaml` and `k8s/web-deployment.yaml` (not `k8s/broken/`). Then `kind delete cluster --name shop` and stop your codespace.

---

Previous: [Lab 43](lab-43-desired-state.md) · Next session: [Lab 44](lab-44-a-name-for-your-pods.md) · [All labs](../README.md)
