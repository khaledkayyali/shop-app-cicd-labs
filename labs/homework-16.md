# Homework 16: Blue/green with one label, a staging shop and four broken roads

**Session 16 · about 3 hours · GitHub Codespaces · submit in Google Classroom**

| Part | What | Points |
|---|---|---|
| A | Labs 44 to 46 and Questions 120 to 128 | 15 |
| B | Blue/green with a Service selector (B1) and a staging namespace (B2) | 40 |
| C | Four broken Services and Ingresses: find the cause, fix each | 20 |
| D | Five questions in your own words | 25 |
| Bonus | A Service without an IP | +10 |

## Start: rebuild everything from files

You deleted the cluster at the end of Lab 46. Bring it back:

```bash
kind create cluster --config k8s/kind-config.yaml
kubectl apply -f k8s/namespace.yaml
kubectl config set-context --current --namespace=shop
kubectl apply -f k8s/reviews-deployment.yaml -f k8s/reviews-service.yaml
kubectl apply -f k8s/web-deployment.yaml -f k8s/web-service.yaml
helm upgrade --install traefik traefik/traefik --version 43.4.0 \
  --namespace traefik --create-namespace --values k8s/traefik-values.yaml --wait
kubectl apply -f k8s/ingress.yaml -f k8s/ingress-reviews-host.yaml
curl -s localhost:8080/health
```

Write down how many minutes it took from nothing to a running shop. Nothing in this homework uses AWS.

## Part A: The labs (15 points)

Labs 44, 45 and 46 done and pushed, with your answers to Questions 120 to 128.

## Part B1: Blue/green with one label (25 points)

In Lab 39 you moved a `#` in `nginx.conf` to switch customers from one version to another. A Service can do the same with its **selector**.

1. Build and push a new version. Change the `TAGLINE` in `web.py` to a sentence of your own, then:

```bash
docker build --build-arg APP_VERSION=3.2 -t <dockerhub-user>/shop-web:3.2 .
docker push <dockerhub-user>/shop-web:3.2
```

2. Write `k8s/web-blue.yaml` and `k8s/web-green.yaml`, two Deployments made from `k8s/web-deployment.yaml`:

    - names `shop-web-blue` and `shop-web-green`, **2** replicas each
    - blue runs `shop-web:3.1`, green runs `shop-web:3.2`
    - one more label, `color: blue` or `color: green`, in **three** places: the Deployment's labels, `matchLabels` and the template's labels
    - keep `app: shop-web` everywhere

3. Add `color: blue` to the `selector` in `k8s/web-service.yaml`. Then apply in this order and remove the old Deployment:

```bash
kubectl apply -f k8s/web-blue.yaml -f k8s/web-green.yaml
kubectl rollout status deployment/shop-web-blue
kubectl rollout status deployment/shop-web-green
kubectl apply -f k8s/web-service.yaml
kubectl delete deployment shop-web
kubectl get endpointslices -l kubernetes.io/service-name=shop-web
```

4. Test green **before** any customer sees it (`kubectl port-forward deployment/shop-web-green 8010:8000`).

5. Start `./watch.sh` in a second terminal. Release green by changing `color: blue` to `color: green` in the file and applying it. Then roll back the same way, and release again.

Submit: both YAML files, the endpoint list before and after the switch, the last line of `watch.sh`, and 3 to 5 sentences: what exactly changes when you switch, why the rollback is instant, what it costs, and how it differs from `kubectl rollout undo` in Lab 43.

## Part B2: A staging shop (15 points)

The team wants to try versions on `staging.shop.local` without touching the real shop.

1. Write `k8s/staging.yaml` with four objects, separated by `---`: a Namespace `staging`; a Deployment `shop-web` in it (1 replica, version 3.2, `STORE_NAME` = `Shop App STAGING`, `REVIEWS_URL` = `http://reviews:8001`); a Service `shop-web` (port 80 to 8000); an Ingress for the host `staging.shop.local`.
2. Apply it and compare:

```bash
curl -s localhost:8080/ | grep -o 'Welcome to [^<]*'
curl -s -H "Host: staging.shop.local" localhost:8080/ | grep -o 'Welcome to [^<]*'
curl -s -H "Host: staging.shop.local" localhost:8080/ | grep -o 'Reviews[^<]*'
```

3. Staging says *Reviews are not available right now.* Explain why, and fix it by changing **one value**, without creating a second reviews service.

Submit: your final `staging.yaml`, the three outputs before and after the fix, and 2 or 3 sentences: how can two Services both be called `shop-web`, and is it a good idea that staging uses the real reviews service?

## Part C: Four broken roads (20 points, 5 each)

Create the four files under `k8s/broken16/` exactly as written and apply each one. For each: copy the symptom, name the station that is broken (Ingress, Service, endpoints, Pod) and the command that proved it, explain the cause, fix it and show it working.

Test C1 and C2 from inside the cluster, with `c1` and then `c2`:

```bash
kubectl run toolbox --image=nginx:1.27-alpine
kubectl exec toolbox -- wget -qO- -T 3 http://c1/health
```

Test C3 and C4 through the gateway. Both should be answered by the **reviews** service, `{"service":"reviews","status":"ok"}`. Look carefully at who really answers:

```bash
curl -s -w ' HTTP %{http_code}\n' -H "Host: c3.shop.local" localhost:8080/health
curl -s -w ' HTTP %{http_code}\n' -H "Host: c4.shop.local" localhost:8080/health
```

`k8s/broken16/c1.yaml`:

```yaml
# Homework 16, case C1
apiVersion: v1
kind: Service
metadata:
  name: c1
  namespace: shop
spec:
  selector:
    app: shop_web
  ports:
    - port: 80
      targetPort: 8000
```

`k8s/broken16/c2.yaml`:

```yaml
# Homework 16, case C2
apiVersion: v1
kind: Service
metadata:
  name: c2
  namespace: shop
spec:
  selector:
    app: shop-web
  ports:
    - port: 80
```

`k8s/broken16/c3.yaml`:

```yaml
# Homework 16, case C3
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: c3
  namespace: default
spec:
  ingressClassName: traefik
  rules:
    - host: c3.shop.local
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: reviews
                port:
                  number: 8001
```

`k8s/broken16/c4.yaml`:

```yaml
# Homework 16, case C4
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: c4
  namespace: shop
spec:
  ingressClassName: nginx
  rules:
    - host: c4.shop.local
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: reviews
                port:
                  number: 8001
```

Useful: `kubectl get endpointslices`, `kubectl describe service <name>`, `kubectl describe ingress <name> -n <namespace>`, `kubectl get ingress -A`, `kubectl get ingressclass`. Delete each broken object when you are done.

## Part D: Questions (25 points, 5 each)

1. Compare **ClusterIP**, **NodePort**, **LoadBalancer** and **Ingress** in a table: who can reach it, when you use it, one disadvantage.
2. A request to `http://reviews:8001` leaves a shop-web Pod. Describe its way to the reviews Pod with these words: CoreDNS, ClusterIP, kube-proxy, EndpointSlice, Pod IP.
3. The Service object has an IP address, but no container and no process listens on it. How can that work?
4. Why does a team put **one** Ingress controller in front of 12 services instead of 12 load balancers? Name two more jobs the gateway can do for all of them.
5. Why should nobody install **ingress-nginx** in a new cluster today? What would you say to a colleague whose production cluster still runs it?

## Bonus: a Service without an IP (+10 points)

Create `k8s/web-headless.yaml`:

```yaml
# Homework 16, bonus: a headless Service. No virtual IP: DNS answers with the Pod IPs themselves.
apiVersion: v1
kind: Service
metadata:
  name: shop-web-headless
  namespace: shop
spec:
  clusterIP: None
  selector:
    app: shop-web
  ports:
    - port: 8000
```

```bash
kubectl apply -f k8s/web-headless.yaml
kubectl get service shop-web-headless
kubectl exec deployment/reviews -- python -c "
import socket
for name in ('shop-web', 'shop-web-headless'):
    print(name, sorted({a[4][0] for a in socket.getaddrinfo(name, None)}))"
kubectl get pods -l app=shop-web -o wide
```

Copy the outputs and explain: what does DNS answer for a normal Service and for a **headless** one, and which kind of program would want the second answer? (Hint: think of a database with one primary and two replicas. Session 19 uses this.)

## Submit in Google Classroom

- Part A: answers to Questions 120 to 128
- Part B1: two YAML files, endpoint lists, the last `watch.sh` line, your sentences
- Part B2: `staging.yaml`, outputs before and after, your sentences
- Part C: symptom, station, command, cause and fix for C1 to C4
- Part D: your five answers
- Bonus: outputs and explanation

Push your `k8s/` files (not `k8s/broken16/`). Then `kind delete cluster --name shop` and stop your codespace.

---

Previous: [Lab 46](lab-46-one-door-many-services.md) · Next session: [Lab 47](lab-47-settings-and-secrets.md) · [All labs](../README.md)
