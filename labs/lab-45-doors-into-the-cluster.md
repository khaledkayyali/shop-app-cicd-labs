# Lab 45: Doors into the cluster

**Session 16 · 40 minutes · GitHub Codespaces**

**Goal:** let a customer outside the cluster reach the shop. Try the simple door (**NodePort**), see why the cloud door (**LoadBalancer**) stays shut on kind, then install a real gateway with **Helm** and write your first **Ingress**.

**Words you will need:** NodePort · LoadBalancer · Ingress · Ingress controller · IngressClass · Helm · chart · release · values · Traefik

Start from the end of Lab 44: the cluster runs, `shop` is your default namespace, and the Services `reviews` and `shop-web` exist (`kubectl get services`).

## Step 1: NodePort, a port on every node (8 minutes)

Create `k8s/web-nodeport.yaml`:

```yaml
# Lab 45: the same Pods, through a port opened on every node.
apiVersion: v1
kind: Service
metadata:
  name: shop-web-nodeport
  namespace: shop
  labels:
    part-of: shop-app
spec:
  type: NodePort
  selector:
    app: shop-web
  ports:
    - port: 80
      targetPort: 8000
      nodePort: 30081      # 30000 to 32767, open on every node
```

```bash
kubectl apply -f k8s/web-nodeport.yaml
kubectl get service shop-web-nodeport
```

`PORT(S)` shows `80:30081/TCP`: the Service's port 80, open as 30081 on **every** node. Our kind configuration connects port 8081 of the codespace to 30081 on the control-plane node, so open port **8081** in the **PORTS** tab, or:

```bash
curl -s localhost:8081 | grep -o 'container [^ ]*'
```

No port-forward this time. The control-plane node runs none of the shop-web Pods, and it still answers. Ask a worker directly:

```bash
WORKER_IP=$(kubectl get node shop-worker -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}')
curl -s http://$WORKER_IP:30081 | grep -o 'container [^ ]*'
```

Any node accepts the request, and kube-proxy sends it to one of the Pods, wherever it runs.

**Question 123:** follow one request from your browser to the Python program: name the four ports it passes (codespace, node, Service, container). Why would you not give customers the address `http://<node-ip>:30081`? Give two reasons.

## Step 2: LoadBalancer, the cloud's door (5 minutes)

```bash
kubectl expose deployment shop-web --name=shop-web-lb --type=LoadBalancer --port=80 --target-port=8000
kubectl get service shop-web-lb
```

`EXTERNAL-IP` says `<pending>`, and it will stay that way. This type asks the **cloud** to create a load balancer. On EKS you would get an AWS load balancer with a public DNS name in a few minutes. kind runs in Docker, so there is nobody to ask.

Delete both extra doors:

```bash
kubectl delete service shop-web-lb
kubectl delete -f k8s/web-nodeport.yaml
```

**Question 124:** why does EXTERNAL-IP stay `<pending>` here, and what would happen on EKS? A company has 12 services that customers must reach. What is wrong with 12 Services of type LoadBalancer?

## Step 3: Helm, the package manager (6 minutes)

The better answer is **one** door with rules: an Ingress controller. It needs a dozen Kubernetes objects (a Deployment, a Service, permissions, an IngressClass…). Nobody writes those by hand: you install a **chart**, a package of templates, with **Helm**.

```bash
helm version --short
```

If you see `command not found`:

```bash
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4 | bash
helm version --short
```

Helm 3 and Helm 4 both work for this lab. Add Traefik's chart repository and look at what the chart offers:

```bash
helm repo add traefik https://traefik.github.io/charts
helm repo update
helm search repo traefik/traefik
helm show values traefik/traefik | head -40
```

`values` are the chart's settings, like `variables.tf` in a Terraform module. You change only the few you need.

## Step 4: Install the gateway (8 minutes)

We use **Traefik** as the Ingress controller. (Many older tutorials install *ingress-nginx*. That project was retired in March 2026 and gets no more security fixes, so do not use it for new work.)

Create `k8s/traefik-values.yaml`:

```yaml
# Lab 45: our settings for the Traefik Helm chart. Everything else keeps the chart's defaults.
service:
  spec:
    type: NodePort         # kind has no cloud load balancer
ports:
  web:
    nodePort: 30080        # codespace port 8080
  websecure:
    nodePort: 30443        # codespace port 8443 (Session 17)
```

```bash
helm install traefik traefik/traefik --version 43.4.0 \
  --namespace traefik --create-namespace \
  --values k8s/traefik-values.yaml --wait
```

`--version` pins the chart, for the same reason you pin image tags. Look at what one command created:

```bash
helm list -A
kubectl get all -n traefik
kubectl get ingressclass
```

One Pod, a Deployment, a Service of type NodePort (`80:30080`, `443:30443`), and an IngressClass named `traefik`. The gateway already listens. Ask it:

```bash
curl -s -w ' HTTP %{http_code}\n' localhost:8080
```

```text
404 page not found
 HTTP 404
```

Good: the door is open, but it has no rules yet, so it knows no page.

## Step 5: Your first Ingress (7 minutes)

An **Ingress** is only a set of rules. The controller reads it and does the work. Create `k8s/ingress.yaml`:

```yaml
# Lab 45: the first Ingress. Everything goes to shop-web.
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: shop
  namespace: shop
  labels:
    part-of: shop-app
spec:
  ingressClassName: traefik     # which controller must act on this Ingress
  rules:
    - http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: shop-web
                port:
                  number: 80
```

```bash
kubectl apply -f k8s/ingress.yaml
kubectl get ingress
kubectl describe ingress shop
curl -s localhost:8080 | grep -o 'container [^ ]*'
```

Open port **8080** in the **PORTS** tab: the shop, through a real gateway. In `describe`, the line for path `/` shows `shop-web:80` with the Pod IPs in brackets behind it.

Nothing restarted. Traefik watches the API server, saw the new Ingress and changed its own configuration.

## Step 6: Change and undo with Helm (6 minutes)

Two copies of the gateway, so that it is not a single point of failure. Add to the end of `k8s/traefik-values.yaml`:

```yaml
deployment:
  replicas: 2
```

```bash
helm upgrade traefik traefik/traefik --version 43.4.0 \
  --namespace traefik --values k8s/traefik-values.yaml --wait
kubectl get pods -n traefik
helm history traefik -n traefik
```

Two Pods, and two **revisions** in the history. Go back to the first one:

```bash
helm rollback traefik 1 -n traefik --wait
kubectl get pods -n traefik
helm history traefik -n traefik
```

One Pod again, and a **third** revision that says `Rollback to 1`. For a small codespace one copy is enough, so remove the two `deployment` lines from the values file again: the file must describe what really runs.

**Question 125:** (a) In your own words: chart, release, values. What do they remind you of in Terraform? (b) Why did the gateway answer `404` before Step 5, and what is the difference between an *Ingress* and an *Ingress controller*?

## Step 7: Save your work

```bash
git add k8s/kind-config.yaml k8s/*-deployment.yaml k8s/*-service.yaml k8s/namespace.yaml k8s/web-nodeport.yaml k8s/traefik-values.yaml k8s/ingress.yaml
git commit -m "Services, Traefik with Helm and a first Ingress"
git push
```

Keep the cluster running for Lab 46.

## Common problems

| Message | What to do |
|---|---|
| `curl: (7) Failed to connect to localhost port 8080` | the cluster was created without the port mappings: Lab 44 Step 1 |
| `provided port is already allocated` on the NodePort | another Service uses 30080 or 30081: `kubectl get services -A \| grep 3008` |
| `cannot re-use a name that is still in use` | Traefik is installed already: use `helm upgrade` instead of `helm install` |
| `helm install` stops with `context deadline exceeded` | the image is still downloading: `kubectl get pods -n traefik`; when it runs, repeat the command with `helm upgrade --install` |
| still `404 page not found` after Step 5 | `ingressClassName` is not `traefik`, or the Ingress is not in the namespace `shop`: `kubectl get ingress -A` |

## Done when

The shop opens on port 8080 through Traefik, `helm history` shows three revisions, and you can answer Questions 123 to 125.

## Submit in Google Classroom

Your answers to Questions 123 to 125 and the output of `helm history traefik -n traefik`.

---

Previous: [Lab 44](lab-44-a-name-for-your-pods.md) · Next: [Lab 46](lab-46-one-door-many-services.md) · [All labs](../README.md)
