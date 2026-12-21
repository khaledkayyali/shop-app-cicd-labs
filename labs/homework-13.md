# Homework 13: Three layers on one machine

**After Session 13 · before the next session · about 3 hours · 100 points (+10 bonus)**

You put a reverse proxy in front of shop-app, so the stack has the three layers of a modern application (presentation, application, data), run two copies of the app behind it, write an honest report about your image, and explain how data and networks work in Docker.

**Before you start:** open your codespace on `shop-app` (with everything from Labs 36 and 37) and log in to Docker Hub. You need nothing in AWS. **At the end, run `docker compose down -v` and stop your codespace.**

## Part A: Labs 35 to 37 (15 points)

Labs 35, 36 and 37 are done, Questions 93 to 101 are answered, and your `image-report.md` is filled in.

## Part B: A proxy in front, two apps behind (40 points)

Today `web` is reachable directly on port 8000. In production, users reach a **reverse proxy** (here nginx; on AWS it was the load balancer from Session 7), and only the proxy reaches the app.

```text
browser ──► proxy (nginx, port 8080) ──► web (gunicorn, 2 copies) ──► db (MySQL)
            presentation                  application                   data
```

### 1. The proxy's configuration

Create `proxy/nginx.conf`:

```nginx
# nginx in front of shop-app: the presentation layer.
# "web" is the service name: Docker's DNS turns it into the web containers' addresses.
server {
    listen 80;

    location / {
        proxy_pass http://web:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
```

### 2. Change `compose.yaml`

Make these changes yourself (no full file is given):

1. Add a service `proxy` with the image `nginx:1.27-alpine`, port `"8080:80"`, the file `./proxy/nginx.conf` mounted **read-only** at `/etc/nginx/conf.d/default.conf`, and `depends_on: [web]`.
2. In `web`, **remove** the whole `ports:` part. Add `expose: ["8000"]` instead (documentation only: the port stays inside the network).
3. Change `web`'s `APP_VERSION` to `"2.1"`.
4. You may remove `adminer` (or keep it).

```bash
docker compose up -d --build
docker compose ps
curl -s localhost:8080
curl localhost:8000
```

Port 8080 shows the shop. Port 8000 no longer answers (`curl: (7) Failed to connect`): the app is reachable only through the proxy.

### 3. Two copies of the app

```bash
docker compose up -d --scale web=2
docker compose restart proxy
docker compose ps
for i in 1 2 3 4 5 6; do curl -s localhost:8080 | grep -o 'container [0-9a-f]*'; done
```

Two `web` containers run, and the container ID in the page changes between requests: nginx sends requests to both copies. (`restart proxy` makes nginx look up the name `web` again and find both addresses.)

**Why this works now and failed before:** with `ports: "8000:8000"`, two copies could not both take port 8000 of the codespace. Only the proxy needs a port on the host.

Submit: your `compose.yaml`, the output of `docker compose ps` with two `web` containers, the six lines of the loop, and three or four sentences: **which part of this stack matches which AWS service from Sessions 7 and 8, and what does nginx do here that the load balancer did there?**

## Part C: Your image report (20 points)

Copy your `image-report.md` from Lab 37 into your submission, and below the table write a short conclusion (6 to 10 sentences):

1. Which single change saved the most **size**? Which saved the most **time**?
2. Which change made the image **safer**, and against which danger?
3. Which number surprised you, and why?
4. One more improvement you would make, and how you would measure it.

## Part D: Five questions (25 points, 5 each)

Answer each in 4 to 6 sentences, in your own words.

1. **Where does data live?** Explain the container's writable layer, a named volume and a bind mount. For each, say when it is deleted.
2. **Names on a network.** In Lab 35, `db2` could not be found by name on the default network, but could on `shopnet`. In Compose you wrote `DB_HOST: db`. Explain how the app finds the database, and why the database needs no `ports:`.
3. **Healthy or just started?** Explain the difference between a container that is *running* and one that is *healthy*. What can go wrong if an app starts before its database is ready, even with a healthcheck? *(Hint: what if the database restarts later?)*
4. **Secrets.** In Lab 37 your passwords were inside an image. List every place a secret can leak in a Docker project (think about images, Git, `docker compose config`, logs, `docker history`), and how to prevent each.
5. **Compose and what comes next.** Compose runs your three layers on **one** machine. What happens to your shop if that machine stops? Name two things a platform that runs containers on **many** machines must do, that Compose does not. *(This is where Kubernetes comes in.)*

## Bonus: an image FROM scratch (+10 points)

Python needs an operating system in the image. A Go program can be compiled into one single file that needs nothing else, so its image can start **from scratch**: an empty image. A **multi-stage build** compiles in a big image, then copies only the result into an empty one.

Make a folder `go-hello` (outside your shop-app code, for example `~/go-hello`) with two files.

`main.go`:

```go
// Homework 13 bonus: a whole web server in one small file.
package main

import (
	"fmt"
	"net/http"
	"os"
)

func main() {
	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		host, _ := os.Hostname()
		fmt.Fprintf(w, "Hello from an image built FROM scratch. Container %s\n", host)
	})
	fmt.Println("listening on :8080")
	if err := http.ListenAndServe(":8080", nil); err != nil {
		fmt.Println(err)
		os.Exit(1)
	}
}
```

`Dockerfile`:

```dockerfile
# Stage 1: a big image with the Go compiler
FROM golang:1.23 AS build
WORKDIR /src
COPY main.go .
# CGO_ENABLED=0: one static file that needs nothing else, not even a C library
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /hello main.go

# Stage 2: an empty image, plus that one file
FROM scratch
COPY --from=build /hello /hello
EXPOSE 8080
ENTRYPOINT ["/hello"]
```

```bash
cd ~/go-hello
docker build -t go-hello .
docker run -d --name go -p 8085:8080 go-hello
curl localhost:8085
docker images go-hello
docker pull golang:1.23
docker images golang
docker exec go sh
```

Submit: the sizes of `go-hello` and `golang:1.23`, the `curl` output, the error from `docker exec go sh`, and two or three sentences: why does the scratch image have no shell, and why is that good for security but harder for debugging? Clean up with `docker rm -f go`.

## Last step: clean up

```bash
docker compose down -v
docker image prune -f
```

Then stop (or delete) your codespace. Your code is safe on GitHub.

## Submit in Google Classroom

- Part A: your `image-report.md`
- Part B: `compose.yaml`, outputs and sentences
- Part C: table and conclusion
- Part D: your five answers
- (bonus) sizes, outputs and sentences

---

Previous: [Lab 37](lab-37-small-and-safe-images.md) · Next session: [Lab 38](lab-38-a-new-service-behind-the-gateway.md) · [All labs](../README.md)
