# Lab 49: HTTPS and the new door

**Session 17 · 35 minutes · GitHub Codespaces**

**Goal:** encrypt the way to the shop with a certificate, then replace the Ingress with its successor, the **Gateway API**, and send one customer in ten to a new version.

**Words you will need:** TLS · certificate / private key · self-signed · TLS termination · CRD · GatewayClass · Gateway · HTTPRoute · `weight` · canary

Start from the end of Lab 48: the shop on port 8080 shows products and reviews.

## Step 1: What does HTTPS say today? (3 minutes)

Port 8443 of the codespace leads to Traefik's HTTPS port since Lab 44. Ask it:

```bash
curl https://localhost:8443/health
curl -kv https://localhost:8443/health 2>&1 | grep -E "issuer|status"
```

The first command refuses: the certificate cannot be verified. With `-k` curl does not check, and you see who signed it: `CN=TRAEFIK DEFAULT CERT`. Traefik invents a certificate until we give it a real one.

## Step 2: A certificate of our own (5 minutes)

```bash
mkdir -p certs
openssl req -x509 -newkey rsa:2048 -nodes -days 90 \
  -keyout certs/shop.key -out certs/shop.crt \
  -subj "/CN=shop.local" -addext "subjectAltName=DNS:shop.local"
echo "certs/" >> .gitignore
kubectl create secret tls shop-tls --cert=certs/shop.crt --key=certs/shop.key
kubectl describe secret shop-tls
```

Two files: `shop.crt` is public, every visitor receives it. `shop.key` is private and must never leave you. The Secret has a type of its own, `kubernetes.io/tls`, with the keys `tls.crt` and `tls.key`.

This certificate is **self-signed**: we vouch for ourselves. For a real domain, an authority such as Let's Encrypt signs it, and a tool like cert-manager renews it in the cluster.

## Step 3: Give it to the Ingress (5 minutes)

In `k8s/ingress.yaml` add the `tls` block, between `ingressClassName` and `rules`:

```yaml
  tls:
    - hosts:
        - shop.local
      secretName: shop-tls       # the certificate and its private key
```

```bash
kubectl apply -f k8s/ingress.yaml
curl --cacert certs/shop.crt --resolve shop.local:8443:127.0.0.1 https://shop.local:8443/health
```

`{"status":"ok","version":"3.1"}`, and **without** `-k`: curl trusts our certificate (`--cacert`) and checked the name. `--resolve` plays the DNS server, because we do not own `shop.local`.

**Question 135:** (a) What exactly does `-k` switch off, and why is it dangerous in a script? (b) Between which two points is the traffic encrypted now, and where does it travel as plain HTTP?

## Step 4: Teach the cluster a new kind (5 minutes)

Ingress is old and small: no weights, no redirects, no clear border between teams. The Kubernetes project now recommends the **Gateway API**. It is not built in, so first install its definitions (CRDs, Custom Resource Definitions):

```bash
kubectl get gateways
kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.0/standard-install.yaml
kubectl get gateways
```

First `the server doesn't have a resource type "gateways"`, then `No resources found`. The API server learned new kinds, without an update.

Now Traefik must listen to them. Add to the end of `k8s/traefik-values.yaml`:

```yaml
providers:
  kubernetesGateway:
    enabled: true          # understand the Gateway API too
gateway:
  enabled: false           # we write our own Gateway in k8s/gateway.yaml
```

```bash
helm upgrade traefik traefik/traefik --version 43.4.0 \
  --namespace traefik --values k8s/traefik-values.yaml --wait
kubectl get gatewayclass
```

`traefik`, with ACCEPTED `True`.

## Step 5: A Gateway and a route (7 minutes)

Create `k8s/gateway.yaml`, the door:

```yaml
# Lab 49: the door. In a company the platform team owns this file.
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: shop-gateway
  namespace: shop
  labels:
    part-of: shop-app
spec:
  gatewayClassName: traefik      # which controller must build this door
  listeners:
    - name: http
      protocol: HTTP
      port: 8000                 # Traefik's own port for HTTP (codespace 8080)
    - name: https
      protocol: HTTPS
      port: 8443                 # Traefik's own port for HTTPS (codespace 8443)
      tls:
        mode: Terminate          # decrypt here, plain HTTP inside the cluster
        certificateRefs:
          - name: shop-tls
```

And `k8s/routes.yaml`, the rules. Compare them with your Ingress:

```yaml
# Lab 49: the rules. In a company the shop team owns this file.
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop
  namespace: shop
  labels:
    part-of: shop-app
spec:
  parentRefs:
    - name: shop-gateway         # which door these rules belong to
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /api/reviews
      backendRefs:
        - name: reviews
          port: 8001
    - matches:
        - path:
            type: PathPrefix
            value: /
      backendRefs:
        - name: shop-web
          port: 80
```

```bash
kubectl apply -f k8s/gateway.yaml -f k8s/routes.yaml
kubectl get gateway,httproute
kubectl get httproute shop -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status}{"\n"}{end}'
```

The Gateway says PROGRAMMED `True`. The route must say `Accepted=True` and `ResolvedRefs=True`: Kubernetes now tells you whether your rules work. An Ingress never did.

Remove the old door and check the new one, on both ports:

```bash
kubectl delete -f k8s/ingress.yaml
curl -s localhost:8080 | grep -o 'Products ([0-9]*)'
curl -s --cacert certs/shop.crt --resolve shop.local:8443:127.0.0.1 https://shop.local:8443/api/reviews
```

**Question 136:** one Ingress became three kinds: GatewayClass, Gateway and HTTPRoute. In a company with one platform team and ten app teams, who writes which one? Why is that better than ten teams editing one Ingress?

## Step 6: One customer in ten (8 minutes)

This is what no Ingress rule could do in Session 16. Create `k8s/web-canary.yaml`, a second version with its own Service. To save time it uses the same image and only another version number:

```yaml
# Lab 49: the new version, beside the old one, with a Service of its own.
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-web-canary
  namespace: shop
  labels:
    app: shop-web-canary
    part-of: shop-app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: shop-web-canary
  template:
    metadata:
      labels:
        app: shop-web-canary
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
            - name: APP_VERSION          # we play a new release: same image, another version number
              value: "4.0"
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
---
apiVersion: v1
kind: Service
metadata:
  name: shop-web-canary
  namespace: shop
  labels:
    part-of: shop-app
spec:
  selector:
    app: shop-web-canary
  ports:
    - port: 80
      targetPort: 8000
```

In `k8s/routes.yaml`, change the last `backendRefs` (the one for `/`):

```yaml
      backendRefs:
        - name: shop-web
          port: 80
          weight: 90
        - name: shop-web-canary
          port: 80
          weight: 10
```

```bash
kubectl apply -f k8s/web-canary.yaml
kubectl rollout status deployment/shop-web-canary
kubectl apply -f k8s/routes.yaml
for i in $(seq 1 50); do curl -s localhost:8080 | grep -o 'version [0-9.]*'; done | sort | uniq -c
```

```text
     45 version 3.1
      5 version 4.0
```

Your numbers may differ a little. Finish the release: set the weights to `0` and `100`, apply, and count again. Then roll back to `100` and `0`.

**Question 137:** (a) In Lab 39 the share was fixed with `weight=9` in `nginx.conf` and a reload. What do you do here, and what happens to running Pods? (b) What would you watch before you raise 10 to 50?

## Step 7: Save, then stop (2 minutes)

```bash
git rm --cached k8s/ingress.yaml 2>/dev/null; rm -f k8s/ingress.yaml
git add .gitignore k8s/
git status
git commit -m "HTTPS and the Gateway API with a canary"
git push
kind delete cluster --name shop
```

`git status` must show neither `certs/` nor `db-secret.env`. Then stop your codespace. Homework 17 starts by rebuilding everything from your files.

## Common problems

| Message | What to do |
|---|---|
| `SSL certificate problem: self-signed certificate` with `--cacert` | the Ingress does not use your Secret yet: check `secretName` and the host `shop.local` |
| `no alternative certificate subject name matches` | you called `localhost`: the certificate is for `shop.local`, use `--resolve` |
| `no matches for kind "Gateway"` | the CRDs of Step 4 are missing |
| `kubectl get gatewayclass` is empty | the `providers` block is not in the values file, or `helm upgrade` did not run |
| Gateway not `PROGRAMMED` | the listener ports must be `8000` and `8443`, Traefik's own ports |
| `ResolvedRefs False` | the route names a Service or port that does not exist: read the message |
| `404 page not found` after deleting the Ingress | the route is not attached: `parentRefs` must name `shop-gateway` |

## Done when

HTTPS works without `-k`, the shop runs through a Gateway and an HTTPRoute, about one request in ten reached version 4.0, and you can answer Questions 135 to 137.

## Submit in Google Classroom

Your answers to Questions 135 to 137, the output of the HTTPS check and of the 50 requests.

---

Previous: [Lab 48](lab-48-a-database-that-remembers.md) · Next: [Homework 17](homework-17.md) · [All labs](../README.md)
