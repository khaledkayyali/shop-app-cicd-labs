# Homework 12: Versions, broken containers and a robot that builds images

**After Session 12 · before Session 13 · about 3 hours · 100 points (+10 bonus)**

You give your image real version numbers, run two versions side by side, fix five broken containers (the problems you will meet at work), and explain the ideas behind containers in your own words.

**Before you start:** open your codespace on `shop-app` and log in to Docker Hub (`docker login -u <dockerhub-user>`). You need nothing in AWS. **Stop your codespace when you finish** to save your free hours.

## Part A: Labs 32 to 34 (15 points)

Labs 32, 33 and 34 are done, Questions 84 to 92 are answered, and your EC2 check printed `[]`.

## Part B: Versions you can trust (40 points)

### 1. The version comes from the build

In Lab 33 the version was written inside the Dockerfile. Make it a **build argument**, so the same Dockerfile builds any version. Replace the line `ENV APP_VERSION=1.1` with:

```dockerfile
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION
```

`ARG` exists only while the image is built; `ENV` stays in the image and is seen by the running app. Build version 1.2:

```bash
docker build --build-arg APP_VERSION=1.2 -t <dockerhub-user>/shop-app:1.2 .
```

### 2. Two versions side by side

```bash
docker run -d --name v11 -p 8001:8000 <dockerhub-user>/shop-app:1.1
docker run -d --name v12 -p 8002:8000 <dockerhub-user>/shop-app:1.2
curl -s localhost:8001
curl -s localhost:8002
```

Each page shows its own version. Copy both outputs.

### 3. Push, and a moving tag

```bash
docker push <dockerhub-user>/shop-app:1.2
docker tag <dockerhub-user>/shop-app:1.2 <dockerhub-user>/shop-app:latest
docker push <dockerhub-user>/shop-app:latest
```

On Docker Hub, open your repository's **Tags** tab. Take a screenshot that shows `1.1`, `1.2` and `latest`. Look at the digest of `1.2` and of `latest`: they are the same image.

### 4. Someone else's image

Pull and run a classmate's image (names are in Discord, channel `#general`), or, if nobody has posted yet, run your own after deleting it locally (`docker rmi`):

```bash
docker run -d --name friend -p 8003:8000 <their-user>/shop-app:1.1
curl -s localhost:8003
```

Copy the output. You ran their app without installing anything they used.

### 5. Clean up

```bash
docker rm -f v11 v12 friend
```

Submit: the changed lines of your Dockerfile, the three `curl` outputs, the Tags screenshot, and two or three sentences: **why do companies deploy `1.2` (or a digest) to production, and never `latest`?**

## Part C: Five broken containers (20 points, 4 each)

Each case below is broken. For each one: **reproduce it**, copy the error or the symptom, **explain the cause in one or two sentences**, and **fix it**. Work in your `shop-app` folder. Create each broken Dockerfile with the name given, and build it with `-f`, for example `docker build -f Dockerfile.c1 -t broken:c1 .`.

**C1: "It runs, but nobody can reach it."** `Dockerfile.c1`:

```dockerfile
FROM python:3.12-slim
WORKDIR /app
COPY . .
RUN pip install -r requirements.txt
CMD ["flask", "--app", "web", "run", "--port", "8000"]
```

Run it with `docker run -d --name c1 -p 8010:8000 broken:c1` and `curl localhost:8010`.

**C2: "The build fails at once."** `Dockerfile.c2`:

```dockerfile
FROM python:3.12-slim
WORKDIR /app
RUN pip install -r requirements.txt
COPY . .
CMD ["python", "web.py"]
```

**C3: "The container keeps stopping."** `Dockerfile.c3`:

```dockerfile
FROM python:3.12-slim
WORKDIR /app
COPY . .
RUN pip install -r requirements.txt
CMD ["python", "app.py"]
```

Run it with `docker run -d --name c3 broken:c3`, then look at `docker ps -a` and `docker logs c3`. Explain what "Exited (0)" means here.

**C4: "The page works on my machine, but not in the browser."** Run your **working** image from Lab 34 like this:

```bash
docker run -d --name c4 <dockerhub-user>/shop-app:1.1
curl localhost:8000
```

**C5: "Port is already allocated."** Run these two commands one after the other:

```bash
docker run -d --name c5a -p 8020:8000 <dockerhub-user>/shop-app:1.1
docker run -d --name c5b -p 8020:8000 <dockerhub-user>/shop-app:1.1
```

Find **two different** fixes.

At the end: `docker rm -f c1 c3 c4 c5a c5b` and delete the `Dockerfile.c*` files (do not commit them).

## Part D: Five questions (25 points, 5 each)

Answer each in 4 to 6 sentences, in your own words.

1. **Container or virtual machine?** Explain the difference using the words *kernel*, *boot time* and *size*. Give one case where a virtual machine is still the better choice.
2. **Image and container.** Use a comparison from daily life (for example a recipe and a meal, or a class and an object). What is stored in an image, and what exists only in a running container?
3. **Layers and cache.** How does Docker decide whether it can reuse a layer? Using your observation from Lab 33 Step 7, propose a better order of the lines in your Dockerfile. *(We do this together in Session 13: try first.)*
4. **`CMD` and `ENTRYPOINT`.** What is the difference? What happened in Lab 33 Step 6 when you wrote a command after the image name?
5. **Where do settings and secrets go?** Your shop will need a database password. List two places where it must **never** be (think about the image and the repository) and one correct way to give it to the container.

## Bonus: a robot that builds your image (+10 points)

Make GitHub Actions build your image on every pull request, and push it to Docker Hub on every merge to `main`, as in Sessions 4 and 5.

1. In your `shop-app` repository on GitHub: **Settings** → **Secrets and variables** → **Actions**. Add a **variable** `DOCKERHUB_USERNAME` (your Docker Hub user) and a **secret** `DOCKERHUB_TOKEN` (a **new** Docker Hub token, Read & Write).
2. Create `.github/workflows/docker.yml`:

```yaml
name: docker

on:
  pull_request:
  push:
    branches: [main]

jobs:
  image:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6

      - uses: docker/setup-buildx-action@v4

      - name: Log in to Docker Hub
        if: github.event_name == 'push'
        uses: docker/login-action@v4
        with:
          username: ${{ vars.DOCKERHUB_USERNAME }}
          password: ${{ secrets.DOCKERHUB_TOKEN }}

      - name: Build, and push only on main
        uses: docker/build-push-action@v7
        with:
          context: .
          push: ${{ github.event_name == 'push' }}
          build-args: APP_VERSION=ci-${{ github.run_number }}
          tags: ${{ vars.DOCKERHUB_USERNAME }}/shop-app:ci-${{ github.run_number }}
```

3. Open a pull request (the job builds, without pushing), merge it (the job builds and pushes).

Submit the link to the merged pull request and a screenshot of the new `ci-…` tag on Docker Hub. In one sentence: why does the pull request build the image but not push it?

## Submit in Google Classroom

- Part A: the Lab 34 check
- Part B: Dockerfile lines, outputs, screenshot and sentences
- Part C: for each case, the error, the cause and the fix
- Part D: your five answers
- (bonus) the pull request link, screenshot and sentence

---

Previous: [Lab 34](lab-34-ship-it.md) · Next session: [Lab 35](lab-35-volumes-and-networks.md) · [All labs](../README.md)
