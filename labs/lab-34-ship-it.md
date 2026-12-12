# Lab 34: Ship it: Docker Hub and EC2

**Session 12 · 35 minutes · GitHub Codespaces, Docker Hub, EC2 console**

**Goal:** upload your image to Docker Hub, download and run it again as if on a new computer, then run the very same image on an EC2 server that never saw your code, and open it from your browser.

**Words you will need:** registry · repository · tag · digest · `docker push` · `docker pull` · architecture (amd64, arm64)

You need the image `shop-app:1.1` from Lab 33 and the Docker Hub login from Lab 32. Your Docker Hub user name is written `<dockerhub-user>`, your AWS name tag `<yourname>`.

## Step 1: Name the image for Docker Hub

An image on Docker Hub is called `<dockerhub-user>/<repository>:<tag>`. Give your image that name. `docker tag` adds a second name to the same image; it copies nothing.

```bash
docker tag shop-app:1.1 <dockerhub-user>/shop-app:1.1
docker images
```

Both names show the same IMAGE ID.

## Step 2: Push

```bash
docker push <dockerhub-user>/shop-app:1.1
```

```text
The push refers to repository [docker.io/<dockerhub-user>/shop-app]
5f70bf18a086: Pushed
...
1.1: digest: sha256:3c1f... size: 2412
```

Most layers say `Mounted from library/python`: Docker Hub already has the Python layers and links them instead of uploading them again. Only your layers are uploaded.

Open `https://hub.docker.com/r/<dockerhub-user>/shop-app` in your browser. Check that the repository is **Public** (EC2 will download it without logging in): if it shows **Private**, open **Settings** in the repository and make it public. It holds only your shop code, never passwords.

**Question 90:** copy the `digest:` line. What is the difference between the tag `1.1` and the digest `sha256:…`? Which one can change later, and which one never changes?

## Step 3: Pull it like a new computer

Delete your local copies and run the image from Docker Hub:

```bash
docker rm -f shop
docker rmi shop-app:1.1 <dockerhub-user>/shop-app:1.1
docker run -d --name shop -p 8000:8000 <dockerhub-user>/shop-app:1.1
curl localhost:8000
```

`Unable to find image ... locally`, then `Pulling from <dockerhub-user>/shop-app`. The page works: Docker Hub had everything needed.

## Step 4: Run it on EC2

Now the same image on a server in AWS. Sign in to AWS with your course user, region **eu-central-1**. Open **EC2** → **Launch instance**:

| Setting | Value |
|---|---|
| Name | `<yourname>-docker` |
| Application and OS image | **Amazon Linux 2023** (the default) |
| Instance type | **t3.micro** |
| Key pair | **Proceed without a key pair** |
| Network settings | **Edit**: default VPC, auto-assign public IP **Enable** |
| Security group | **Create security group**, name `<yourname>-docker-sg`. Remove the SSH rule. Add **HTTP**, source **Anywhere** |

**Advanced details** → **User data**. Paste, and replace `<dockerhub-user>`:

```bash
#!/bin/bash
# Install Docker Engine and start it now and at every boot
dnf install -y docker
systemctl enable --now docker
# Run shop-app: port 80 of the server leads to port 8000 of the container
docker run -d --name shop --restart unless-stopped -p 80:8000 \
  -e STORE_NAME="Shop App on EC2" \
  <dockerhub-user>/shop-app:1.1
```

**Launch instance**. Wait about two minutes, then open `http://<public IPv4 address>` (with `http`, not `https`).

The page says **Shop App on EC2**, version 1.1, served by a container ID. The server has no Git, no copy of your code and no Flask: only Docker and your image.

**Question 91:** in Session 7, every server ran `dnf install -y nginx` and wrote its page at boot. Here the server only installed Docker. What did the server download instead, and what are two advantages of this way?

## Step 5: One image, three places

| Where | Command that started it | Same image? |
|---|---|---|
| Your codespace | `docker run ... <dockerhub-user>/shop-app:1.1` | yes |
| Docker Hub | `docker push` | it **is** the image |
| EC2 | user data: `docker run ... <dockerhub-user>/shop-app:1.1` | yes |

On the EC2 page and in your codespace, the text "Welcome back to" and `version 1.1` are identical; only `STORE_NAME` differs, because it came from `-e`.

**Question 92:** the codespace and t3.micro both use Intel/AMD processors (`amd64`). If a classmate built the image on a Mac with an Apple M chip (`arm64`) and pushed it, what could happen on the t3.micro, and how could they avoid it? *Hint: `docker buildx build --platform`.*

## Step 6: Clean up

**AWS:** select `<yourname>-docker` → **Instance state** → **Terminate instance**. When it shows **Terminated**, delete the security group `<yourname>-docker-sg` (**Security Groups** → select → **Actions** → **Delete security groups**).

Check from CloudShell that nothing is left:

```bash
aws ec2 describe-instances --filters "Name=tag:Name,Values=<yourname>-*" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId'
```

It must print `[]`.

**Codespace:**

```bash
docker rm -f shop
```

Keep the repository on Docker Hub: Homework 12 uses it.

## Common problems

| Message | What to do |
|---|---|
| `denied: requested access to the resource is denied` | The name must start with **your** Docker Hub user name, and you must be logged in (`docker login`). |
| `An image does not exist locally with the tag` | Tag first (Step 1), with exactly the same name. |
| The EC2 page does not load after 3 minutes | Check `http://` (not https), the HTTP rule in the security group, and the user name in the user data. |
| EC2 page still fails | **Actions** → **Monitor and troubleshoot** → **Get system log**: look for `docker` errors, for example `pull access denied` (the repository is private, or the name is wrong). |
| `exec format error` in the container log | The image was built for another processor (arm64). Build it in the codespace. |
| `UnauthorizedOperation` when launching | Instance type must be t3.micro, region eu-central-1. |

## Done when

Your image is on Docker Hub, you ran it from Docker Hub in the codespace and on EC2, the EC2 instance and its security group are deleted, and you can answer Questions 90 to 92.

## Submit in Google Classroom

Your answers to Questions 90 to 92, the link to your Docker Hub repository, a screenshot of the EC2 page, and the `[]` from the check.

---

Previous: [Lab 33](lab-33-your-first-dockerfile.md) · Next: [Homework 12](homework-12.md) · [All labs](../README.md)
