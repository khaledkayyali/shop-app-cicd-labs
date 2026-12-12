# Lab 32: Your first containers

**Session 12 · 35 minutes · GitHub Codespaces**

**Goal:** get a Linux machine with Docker in your browser, run your first containers, open a web server that runs in a container, look inside it, and see with your own eyes that a container forgets everything when it is deleted.

**Words you will need:** image · container · Docker Engine · Docker Hub · `docker run` · port publishing (`-p`) · `docker exec`

Today we work in **GitHub Codespaces**: a small Linux computer in the cloud, with VS Code and Docker already installed. It is free for personal GitHub accounts (60 hours a month on the default 2-core machine). We do **not** use AWS until Lab 34.

## Step 1: Open a codespace

1. Open **your** `shop-app` repository on github.com.
2. Click the green **Code** button, then the **Codespaces** tab, then **Create codespace on main**.
3. Wait one or two minutes. VS Code opens in the browser, with a **terminal** at the bottom. If you see no terminal: menu (☰) → **Terminal** → **New Terminal**.

Check that Docker is there:

```bash
docker version
docker compose version
```

`docker version` prints two parts: **Client** (the `docker` command you type) and **Server** (Docker Engine, the program that actually runs containers). Both must appear.

## Step 2: A Docker Hub account and login

Images are downloaded from **Docker Hub**. Docker Hub limits downloads (pulls) for people who are not signed in, and a codespace shares its internet address with other users, so we always sign in. You also need the account in Lab 34 to upload your own image.

1. Go to [hub.docker.com](https://hub.docker.com) and create a free **Personal** account. Your Docker Hub user name is written `<dockerhub-user>` below. It is all lower case.
2. Click your picture (top right) → **Account settings** → **Personal access tokens** → **Generate new token**. Description: `codespaces`, access permissions: **Read & Write**. Copy the token: it is shown only once.
3. In the codespace terminal:

```bash
docker login -u <dockerhub-user>
```

Paste the **token** (not your password) when it asks for a password. Nothing appears while you paste: that is normal. You should see `Login Succeeded`.

A token can be deleted on Docker Hub at any time, without changing your password. Never put it in a file in your repository.

## Step 3: Hello, world

```bash
docker run hello-world
```

```text
Unable to find image 'hello-world:latest' locally
latest: Pulling from library/hello-world
...
Hello from Docker!
This message shows that your installation appears to be working correctly.

To generate this message, Docker took the following steps:
 1. The Docker client contacted the Docker daemon.
 2. The Docker daemon pulled the "hello-world" image from the Docker Hub.
 3. The Docker daemon created a new container from that image which runs the
    executable that produces the output you are currently reading.
 4. The Docker daemon streamed that output to the Docker client, which sent it
    to your terminal.
```

Run the same command again. The first two lines are gone: the image is already on this machine.

```bash
docker images
docker ps -a
```

`docker images` lists the **images** (the packages). `docker ps -a` lists the **containers** (each run of an image), including stopped ones. The hello-world container has the status `Exited (0)`: its program printed the message and ended, so the container ended too.

**Question 84:** in your own words, what are the four steps hello-world describes? Which program is the client and which is the daemon?

## Step 4: A web server in a container

```bash
docker run -d --name web1 -p 8080:80 nginx:1.27-alpine
```

| Part | Meaning |
|---|---|
| `-d` | detached: run in the background and give the terminal back |
| `--name web1` | a name we choose, instead of a random one |
| `-p 8080:80` | port 8080 of the codespace leads to port 80 of the container |
| `nginx:1.27-alpine` | the image: nginx, version 1.27, built on Alpine Linux |

```bash
docker ps
curl localhost:8080
```

`docker ps` shows `0.0.0.0:8080->80/tcp` in the PORTS column. `curl` prints the "Welcome to nginx!" page.

Now open it in your browser: at the bottom, open the **PORTS** tab, find port **8080**, and click the globe icon (**Open in Browser**). The address is private to you: GitHub asks you to sign in if someone else tries it.

```bash
docker logs web1
```

You see one line per request, including the one from your browser.

**Question 85:** in `-p 8080:80`, which number belongs to the codespace and which to the container? Try to start a second container with the same `-p 8080:80` (`docker run -d --name web9 -p 8080:80 nginx:1.27-alpine`). What error do you get, and why? Delete it with `docker rm web9`.

## Step 5: Inside the container

```bash
docker exec -it web1 sh
```

You now have a shell **inside** the container. The prompt changes. Try:

```sh
cat /etc/os-release
hostname
ps
```

- `os-release` says **Alpine Linux**, although the codespace runs Ubuntu: the container brings its own files.
- `hostname` is the container's ID, the same one `docker ps` shows.
- `ps` shows very few processes: nginx is process number **1**. The container sees only its own processes.

Change the page, then leave:

```sh
echo '<h1>Changed inside the container</h1>' > /usr/share/nginx/html/index.html
exit
```

Refresh the browser tab: the new heading appears.

## Step 6: A container forgets

Delete the container and start a new one from the same image:

```bash
docker rm -f web1
docker run -d --name web1 -p 8080:80 nginx:1.27-alpine
curl -s localhost:8080 | head -4
```

The page is "Welcome to nginx!" again. Your change is gone.

**Question 86:** where was your changed `index.html` stored, and why did it disappear? Where should data live that must survive (orders, users, uploaded pictures)? *Hint: Session 13 starts here.*

## Step 7: Many containers, one image

```bash
docker run -d --name web2 -p 8081:80 nginx:1.27-alpine
docker run -d --name web3 -p 8082:80 nginx:1.27-alpine
docker ps
docker stats --no-stream
```

Three web servers from one image, started in about a second each. `docker stats` shows how little memory each one uses (a few MB). A virtual machine would need hundreds of MB and a minute to boot.

## Step 8: The life of a container

```bash
docker stop web2
docker ps -a
docker start web2
docker run alpine:3.20 echo "I run and I exit"
docker ps -a
```

`stop` and `start` keep the container (and its changes); `rm` deletes it. The alpine container ran `echo`, which ended at once, so the container is `Exited (0)` right away: **a container lives exactly as long as its main process.**

## Step 9: Clean up

```bash
docker rm -f web1 web2 web3
docker container prune -f
docker ps -a
```

The last command must show no containers. Keep the images: the next lab is faster with them.

## Common problems

| Message | What to do |
|---|---|
| `Cannot connect to the Docker daemon` | The codespace is still starting. Wait 30 seconds, or menu → **Codespaces: Rebuild Container**. |
| `toomanyrequests: You have reached your pull rate limit` | You are not signed in to Docker Hub: do Step 2. |
| `unauthorized: incorrect username or password` | Use the **token** as the password, and your Docker Hub user name in lower case. |
| `Bind for 0.0.0.0:8080 failed: port is already allocated` | Another container uses that port: `docker ps`, then use another port or remove it. |
| `Conflict. The container name "/web1" is already in use` | `docker rm -f web1`, then run again. |
| Port 8080 is not in the PORTS tab | Click **Add Port** and type 8080. |

## Done when

You ran hello-world and three nginx containers, changed a page inside a container and saw the change vanish, everything is cleaned up, and you can answer Questions 84 to 86.

## Submit in Google Classroom

Your answers to Questions 84 to 86, and the output of `docker images`.

**Codespaces hours:** a codespace stops by itself after 30 minutes without use. To stop it now: github.com → your picture → **Your codespaces** → **⋯** → **Stop codespace**.

---

Previous: [Homework 11](homework-11.md) · Next: [Lab 33](lab-33-your-first-dockerfile.md) · [All labs](../README.md)
