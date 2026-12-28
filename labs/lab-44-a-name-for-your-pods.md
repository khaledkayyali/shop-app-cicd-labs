# Lab 44: A name for your Pods

**Session 16 · 35 minutes · GitHub Codespaces**

**Goal:** give the reviews Pods a stable name with a **Service**, and watch shop-web find them by that name without being restarted. Then see how the name works: labels, endpoints and the cluster's DNS.

**Words you will need:** Service · ClusterIP · selector · endpoint · EndpointSlice · kube-proxy · CoreDNS · FQDN · `port` / `targetPort` · load balancing

```text
                       Service "reviews"
 shop-web Pod          10.96.x.x:8001                 reviews Pod
 ┌───────────┐  name   ┌──────────────┐  label        ┌──────────────┐
 │ web       │ ──────► │ app: reviews │ ────────────► │ 10.244.x.x   │
 └───────────┘ CoreDNS └──────────────┘ EndpointSlice │ :8001        │
                                                      └──────────────┘
```

Open your codespace on `shop-app` and log in to Docker Hub. You need your two public images from Session 15: `<dockerhub-user>/shop-web:3.1` and `<dockerhub-user>/shop-reviews:1.0`. Nothing in this lab uses AWS.

## Step 1: The cluster, with doors (9 minutes)

Today some traffic must enter the cluster from outside, so the nodes need ports opened in Docker. Replace `k8s/kind-config.yaml`:

```yaml
# Session 16: the "shop" cluster again, now with doors to the outside.
# extraPortMappings: codespace port (hostPort) -> port on the control-plane node (containerPort).
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: shop
nodes:
  - role: control-plane
    extraPortMappings:
      - containerPort: 30080   # the gateway, HTTP (Labs 45 and 46)
        hostPort: 8080
      - containerPort: 30081   # a plain NodePort (Lab 45)
        hostPort: 8081
      - containerPort: 30443   # the gateway, HTTPS (Session 17)
        hostPort: 8443
  - role: worker
  - role: worker
```

```bash
kind create cluster --config k8s/kind-config.yaml
kubectl get nodes
```

(If a cluster named `shop` still exists: `kind delete cluster --name shop` first. Port mappings can only be set when the cluster is created.)

You need three files from Homework 15. If you have them, check the two `replicas` numbers; if not, create them now.

`k8s/namespace.yaml`:

```yaml
# A namespace for everything that belongs to shop-app (the same as in Homework 15).
apiVersion: v1
kind: Namespace
metadata:
  name: shop
  labels:
    part-of: shop-app
```

`k8s/reviews-deployment.yaml` (**1** replica today):

```yaml
# The reviews service. One copy: each Pod still keeps its own data (Session 17 fixes that).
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
  selector:
    matchLabels:
      app: reviews
  template:
    metadata:
      labels:
        app: reviews
        part-of: shop-app
    spec:
      containers:
        - name: reviews
          image: <dockerhub-user>/shop-reviews:1.0
          ports:
            - containerPort: 8001
```

`k8s/web-deployment.yaml` (**3** replicas):

```yaml
# shop-web in the shop namespace, three copies.
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-web
  namespace: shop
  labels:
    app: shop-web
    part-of: shop-app
spec:
  replicas: 3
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
          env:
            - name: STORE_NAME
              value: "Shop App on Kubernetes"
            - name: REVIEWS_URL
              value: "http://reviews:8001"
```

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/reviews-deployment.yaml -f k8s/web-deployment.yaml
kubectl config set-context --current --namespace=shop
kubectl get pods -o wide
```

The third command makes `shop` your default namespace, so you do not type `-n shop` all day. Wait until all four Pods are `Running`.

## Step 2: A Pod IP is a bad address (4 minutes)

Look at the IP column and write down the IP of the reviews Pod. Then replace the Pod:

```bash
kubectl delete pod -l app=reviews
kubectl get pods -l app=reviews -o wide
```

The Deployment made a new Pod, with a **new name and a new IP**. Any program that had saved the old IP is now broken.

Now ask shop-web for its page:

```bash
kubectl port-forward deployment/shop-web 8000:8000
```

Open port **8000** in the **PORTS** tab: *Reviews are not available right now.* shop-web asks for `http://reviews:8001`, and nobody in the cluster answers to that name yet. Keep this terminal open, and work in a **second terminal** from here.

## Step 3: The Service (6 minutes)

Create `k8s/reviews-service.yaml`:

```yaml
# Lab 44: a stable name and address for the reviews Pods.
apiVersion: v1
kind: Service
metadata:
  name: reviews            # this becomes the DNS name
  namespace: shop
  labels:
    app: reviews
    part-of: shop-app
spec:
  type: ClusterIP          # the default: reachable only inside the cluster
  selector:
    app: reviews           # send traffic to Pods with this label
  ports:
    - port: 8001           # the Service's port
      targetPort: 8001     # the container's port
```

```bash
kubectl apply -f k8s/reviews-service.yaml
kubectl get service reviews
```

```text
NAME      TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)    AGE
reviews   ClusterIP   10.96.140.22   <none>        8001/TCP   5s
```

Refresh the shop page: **Reviews (0)**. You did not restart or change shop-web. The name simply started to exist.

Who is behind the Service?

```bash
kubectl get endpointslices -l kubernetes.io/service-name=reviews
kubectl get pods -l app=reviews -o wide
```

The ENDPOINTS column shows the Pod's IP. Kubernetes keeps this list up to date by itself. Prove it:

```bash
kubectl delete pod -l app=reviews
kubectl get endpointslices -l kubernetes.io/service-name=reviews
```

Run the second command again after a few seconds: a new IP is in the list, while the Service's own CLUSTER-IP did not change.

**Question 120:** the reviews Pod got a new IP twice in this lab, and shop-web still finds it. Explain how: what does the Service look for, and which list does Kubernetes keep up to date?

## Step 4: The name, inside the cluster (6 minutes)

Ask the cluster's DNS from inside a shop-web Pod:

```bash
kubectl exec deployment/shop-web -- getent hosts reviews
kubectl exec deployment/shop-web -- cat /etc/resolv.conf
```

```text
10.96.140.22    reviews.shop.svc.cluster.local
```

```text
search shop.svc.cluster.local svc.cluster.local cluster.local
nameserver 10.96.0.10
options ndots:5
```

The nameserver `10.96.0.10` is a Service too: CoreDNS (`kubectl get service -n kube-system kube-dns`). The full name is `<service>.<namespace>.svc.cluster.local`, and the `search` line lets you leave the end off.

Now ask from **another namespace**:

```bash
kubectl run toolbox -n default --image=nginx:1.27-alpine
kubectl wait -n default --for=condition=Ready pod/toolbox --timeout=60s
kubectl exec -n default toolbox -- wget -qO- -T 3 http://reviews:8001/health
kubectl exec -n default toolbox -- wget -qO- -T 3 http://reviews.shop:8001/health
```

The first fails with `bad address 'reviews:8001'`. The second answers `{"service":"reviews","status":"ok"}`.

**Question 121:** why did `reviews` fail from the `default` namespace while `reviews.shop` worked? Write the full name of the shop-web Service you will create in Step 5.

## Step 5: One name, three Pods (6 minutes)

Create `k8s/web-service.yaml`. Look at the two ports: they are different on purpose.

```yaml
# Lab 44: a stable name and address for the shop-web Pods.
apiVersion: v1
kind: Service
metadata:
  name: shop-web
  namespace: shop
  labels:
    app: shop-web
    part-of: shop-app
spec:
  type: ClusterIP
  selector:
    app: shop-web
  ports:
    - port: 80             # callers use http://shop-web
      targetPort: 8000     # gunicorn listens here
```

```bash
kubectl apply -f k8s/web-service.yaml
kubectl get endpointslices -l kubernetes.io/service-name=shop-web
```

Three endpoints, all on port `8000`. Call the Service 12 times and see which Pod answered:

```bash
kubectl exec -n default toolbox -- sh -c \
  'for i in $(seq 1 12); do wget -qO- http://shop-web.shop/ | grep -o "container [^ ]*"; done' | sort | uniq -c
```

```text
      5 container shop-web-7c9d8b6f5-4xk2p
      3 container shop-web-7c9d8b6f5-9qzlm
      4 container shop-web-7c9d8b6f5-tn6wd
```

The Service spreads the requests over the Pods, at random. Your counts will differ. Change the number of Pods and look again:

```bash
kubectl scale deployment shop-web --replicas=5
kubectl get endpointslices -l kubernetes.io/service-name=shop-web
kubectl scale deployment shop-web --replicas=3
```

In Session 14 nginx needed a reload to learn about new containers. Here the list follows the Pods.

## Step 6: What a Service cannot fix (4 minutes)

Add a review. Your port-forward leads to shop-web, not to reviews, so send it from inside the cluster, through the Service:

```bash
kubectl exec deployment/shop-web -- python -c "
import json, urllib.request as u
data = json.dumps({'product': 'Backpack', 'stars': 5, 'text': 'Found by name'}).encode()
request = u.Request('http://reviews:8001/api/reviews', data, {'Content-Type': 'application/json'})
print(u.urlopen(request).read().decode())"
```

Refresh the shop: **Reviews (1)**. Now run two reviews Pods, and refresh the page 6 to 8 times:

```bash
kubectl scale deployment reviews --replicas=2
```

Sometimes **Reviews (1)**, sometimes **Reviews (0)**. The Service sends each request to one of the two Pods, and each Pod has its own data (you met this in Homework 15). Go back to one:

```bash
kubectl scale deployment reviews --replicas=1
```

**Question 122:** (a) In `web-service.yaml`, what is the difference between `port: 80` and `targetPort: 8000`? Which one must match the program in the container? (b) Why did the number of reviews jump between 1 and 0, and why is that not the Service's fault?

Stop the port-forward with **Ctrl+C**. Keep the cluster running for Lab 45.

## Common problems

| Message | What to do |
|---|---|
| `Bind for 0.0.0.0:8080 failed: port is already allocated` on create | an old container uses the port: `docker ps`, `docker rm -f <name>`, then `kind delete cluster --name shop` and create again |
| `ImagePullBackOff` | the image name still says `<dockerhub-user>`, or the repository is private |
| ENDPOINTS shows `<unset>` or nothing | the Service's `selector` does not match the Pods' labels: `kubectl get pods --show-labels` |
| page still says *Reviews are not available* | check `REVIEWS_URL` in `web-deployment.yaml` and the Service's name: both must be `reviews` |
| `error: unable to forward port` after deleting a Pod | the port-forward was tied to that Pod: start it again |
| `No resources found in default namespace` | your default namespace is not `shop`: `kubectl config set-context --current --namespace=shop` |

## Done when

The shop page shows reviews found by name, three shop-web Pods answer behind one Service, and you can answer Questions 120 to 122.

## Submit in Google Classroom

Your answers to Questions 120 to 122 and the output of the 12 calls in Step 5.

---

Previous: [Homework 15](homework-15.md) · Next: [Lab 45](lab-45-doors-into-the-cluster.md) · [All labs](../README.md)
