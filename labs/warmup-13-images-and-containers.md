# Warm-up: Your own image, your own containers

**Session 13 · 20 minutes · GitHub Codespaces · review of Session 12**

**Goal:** before we add databases and Compose, make sure the three words from Session 12 are solid. You write a recipe (**Dockerfile**), turn it into a package (**image**), and run copies of it (**containers**). Then you prove three facts that the rest of the course depends on.

| Word | What it is | Made with |
|---|---|---|
| Dockerfile | a text recipe | your editor |
| Image | a fixed, read-only package built from the recipe | `docker build` |
| Container | one running copy of an image | `docker run` |

Open your codespace on `shop-app` and log in to Docker Hub (`docker login -u <dockerhub-user>`). Nothing in this lab uses AWS.

## Step 1: Write a recipe (3 minutes)

Work in a new folder, outside your repository:

```bash
mkdir -p ~/my-site && cd ~/my-site
echo '<h1>My first image</h1>' > index.html
```

Create a file named `Dockerfile` in that folder (in the editor: `code ~/my-site/Dockerfile`) with two lines:

```dockerfile
FROM nginx:1.27-alpine
COPY index.html /usr/share/nginx/html/index.html
```

- `FROM`: start from an image someone already made (nginx, a web server).
- `COPY`: put **your** file inside it, where nginx looks for its home page.

Almost every real Dockerfile starts the same way: a ready base image, then your own files on top.

## Step 2: Recipe → image (3 minutes)

```bash
docker build -t my-site:1.0 .
docker images
docker history my-site:1.0
```

- `-t my-site:1.0` gives the image a **name** and a **tag** (version). Never rely on `latest`.
- The dot `.` is the **build context**: the folder whose files `COPY` can use.
- `docker history` shows the **layers**: the nginx layers at the bottom, your one `COPY` layer on top.

## Step 3: Image → containers (4 minutes)

```bash
docker run -d --name site1 -p 8090:80 my-site:1.0
docker run -d --name site2 -p 8091:80 my-site:1.0
docker ps
```

Open ports **8090** and **8091** in the **PORTS** tab: both show "My first image". One image, two containers.

Look inside one of them:

```bash
docker exec site1 cat /usr/share/nginx/html/index.html
docker logs site1
```

**Question W1:** in your own words, what is the difference between an image and a container? Which command made each one in this lab?

## Step 4: Fact 1, an image never changes (4 minutes)

Change your page on disk:

```bash
echo '<h1>Version 2</h1>' > index.html
```

Refresh port 8090. It still says "My first image".

The image was built from the **old** file. To ship the change, build a **new version** and run it next to the old one:

```bash
docker build -t my-site:2.0 .
docker run -d --name site3 -p 8092:80 my-site:2.0
docker images my-site
```

Port 8090 shows version 1, port 8092 shows version 2, at the same time. Going back is one command: run `my-site:1.0` again. This is how companies release and roll back.

**Question W2:** why did port 8090 not change after you edited `index.html`? What are the two commands that put a change into production?

## Step 5: Fact 2, the build cache (2 minutes)

Build again without changing anything:

```bash
docker build -t my-site:2.0 .
```

Every step says `CACHED` and the build is instant. Now change the page and build once more:

```bash
echo '<h1>Version 3</h1>' > index.html
docker build -t my-site:3.0 .
```

`FROM` is still `CACHED`, but `COPY` runs again, because the file it copies changed.

**Question W3:** Docker reuses a layer only when what is true? Why does this matter for shop-app's Dockerfile from Lab 33, where `COPY . .` came before `pip install`? *Hint: Lab 37 today fixes it.*

## Step 6: Fact 3, a container forgets (2 minutes)

Change the page **inside** a running container, then replace the container:

```bash
docker exec site2 sh -c 'echo "<h1>Changed inside</h1>" > /usr/share/nginx/html/index.html'
curl -s localhost:8091
docker rm -f site2
docker run -d --name site2 -p 8091:80 my-site:1.0
curl -s localhost:8091
```

The change is gone: it lived in the container's **writable layer**, which was deleted with the container. That is the problem Lab 35 solves today with **volumes**.

## Step 7: Clean up (1 minute)

```bash
docker rm -f site1 site2 site3
docker image rm my-site:1.0 my-site:2.0 my-site:3.0
docker ps -a
cd ~
```

`docker ps -a` must show no containers.

## Quick review: Session 12 in one table

| You want to | Command |
|---|---|
| build an image from a Dockerfile | `docker build -t name:tag .` |
| run a container in the background with a port | `docker run -d --name x -p HOST:CONTAINER image:tag` |
| give a setting at run time | `docker run -e KEY=value …` |
| list running / all containers | `docker ps` / `docker ps -a` |
| see a container's output | `docker logs x` |
| run a command inside a container | `docker exec -it x sh` |
| stop / start / delete a container | `docker stop x` / `docker start x` / `docker rm -f x` |
| list / delete images | `docker images` / `docker image rm name:tag` |
| upload / download an image | `docker push user/name:tag` / `docker pull user/name:tag` |

| Symptom | Usual cause |
|---|---|
| `port is already allocated` | another container already uses that host port |
| `Exited (0)` right after start | the main program finished: a container lives as long as its main process |
| `Exited (1)` | the program crashed: read `docker logs x` |
| page empty through `-p`, works inside | the app listens on `127.0.0.1` instead of `0.0.0.0` |
| `exec format error` | image built for arm64 (Apple M) running on amd64 |
| `toomanyrequests` | not logged in to Docker Hub |

## Submit in Google Classroom

Your answers to Questions W1 to W3, and the output of `docker images my-site` from Step 4.

---

Previous: [Homework 12](homework-12.md) · Next: [Lab 35](lab-35-volumes-and-networks.md) · [All labs](../README.md)
