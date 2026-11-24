# Lab 23: Terraform, first steps

**Session 9 · 30 minutes · CloudShell**

**Goal:** install Terraform in CloudShell, describe an S3 bucket and a file in code, and take them through the whole life cycle: `init`, `plan`, `apply`, change, `destroy`.

**Words you will need:** infrastructure as code · provider · resource · `init` · `plan` · `apply` · `destroy` · state

Region **eu-central-1**. Every name starts with your name tag, for example `omar-awaisha`. In this lab it is written `<yourname>`.

## Step 1: Install Terraform in CloudShell

Open **CloudShell**. Check the CPU type first:

```bash
uname -m
```

It should print `x86_64`. Copy this whole block and press Enter:

```bash
mkdir -p ~/bin
V=$(curl -s https://checkpoint-api.hashicorp.com/v1/check/terraform | jq -r .current_version)
curl -sSfLo /tmp/tf.zip "https://releases.hashicorp.com/terraform/$V/terraform_${V}_linux_amd64.zip"
unzip -o -q /tmp/tf.zip terraform -d ~/bin && rm /tmp/tf.zip
cat >> ~/.bashrc <<'EOF'
export PATH="$HOME/bin:$PATH"
export TF_PLUGIN_CACHE_DIR=/tmp/terraform-plugins
mkdir -p "$TF_PLUGIN_CACHE_DIR"
EOF
source ~/.bashrc
terraform -version
```

You should see `Terraform v1.` and a version number.

*Why `/tmp`?* CloudShell keeps only **1 GB** in your home folder, and the AWS provider alone is about 780 MB. Terraform itself stays in `~/bin` and survives when CloudShell restarts. The provider goes to `/tmp`, which CloudShell empties when your session ends. That is fine: `terraform init` downloads it again.

## Step 2: Your first Terraform file

```bash
mkdir -p ~/tf/lab23 && cd ~/tf/lab23
nano main.tf
```

Paste this, and change both `<yourname>` to your name tag:

```hcl
terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "eu-central-1"
}

# A bucket. Bucket names are global, so Terraform adds random characters after the prefix.
resource "aws_s3_bucket" "notes" {
  bucket_prefix = "<yourname>-tf-notes-"

  tags = {
    Name      = "<yourname>-tf-notes"
    ManagedBy = "terraform"
  }
}

# A file inside the bucket. It points to the bucket, so Terraform creates the bucket first.
resource "aws_s3_object" "hello" {
  bucket       = aws_s3_bucket.notes.id
  key          = "hello.txt"
  content      = "Hello from Terraform"
  content_type = "text/plain"
}

output "bucket" {
  value = aws_s3_bucket.notes.bucket
}
```

Save with **Ctrl+O**, Enter, and exit with **Ctrl+X**.

Read the file before you go on. Three blocks tell Terraform *which tools* to use (`terraform`, `provider`). Two blocks describe *what should exist* (`resource`). One block prints a value at the end (`output`).

## Step 3: `terraform init`

```bash
terraform init
```

Init reads your file, finds the `aws` provider, downloads it and prepares the folder. Look at what appeared:

```bash
ls -la
ls -l .terraform/providers/registry.terraform.io/hashicorp/aws/*/
```

**Question 57:** what did `terraform init` download, and where did it put it? What is the new file `.terraform.lock.hcl` for? *Hint: open it with `cat`, and think about a teammate who runs `init` next month.*

## Step 4: Tidy and check

```bash
terraform fmt
terraform validate
```

`fmt` lines up your code the standard way. `validate` checks the syntax without talking to AWS. Try it: remove one `"` from the file, run `terraform validate`, read the error, and put the `"` back.

## Step 5: `terraform plan`

```bash
terraform plan
```

Read the plan from the top. Every line with `+` will be **created**. Some values say `(known after apply)`: AWS decides them, for example the final bucket name. The last line is the summary:

```text
Plan: 2 to add, 0 to change, 0 to destroy.
```

Nothing exists yet. A plan only tells you what *would* happen.

## Step 6: `terraform apply`

```bash
terraform apply
```

Terraform shows the plan again and asks. Type `yes`. When it finishes, it prints the output `bucket`. Check that it is real:

```bash
aws s3 ls | grep tf-notes
aws s3 cp "s3://$(terraform output -raw bucket)/hello.txt" -
```

The second command prints `Hello from Terraform`.

## Step 7: Look at the state

```bash
ls -l terraform.tfstate
terraform state list
terraform state show aws_s3_bucket.notes
```

`terraform.tfstate` is Terraform's memory: which real bucket belongs to `aws_s3_bucket.notes` in your code. Never edit it by hand.

## Step 8: Run it again, then change it

Run the plan again, without changing anything:

```bash
terraform plan
```

**Question 58:** what does the second plan say, and why? What would happen if you ran `vpc.sh` from Homework 8 twice? Which behavior do you want in a company?

Now add one tag to the bucket in `main.tf`, under `ManagedBy`:

```hcl
    Session   = "9"
```

```bash
terraform plan
terraform apply
```

This time the plan shows `~` and `update in-place`: Terraform changes only what is different, and the bucket stays.

## Step 9: `terraform destroy`

```bash
terraform destroy
```

Read the plan (`-` means destroy), type `yes`, and **watch the order** of the lines that say `Destroying...` and `Destruction complete`.

**Question 59:** in what order did Terraform delete the file and the bucket? How did it know the order, when you never wrote one?

Check that nothing is left. This must print nothing:

```bash
aws s3 ls | grep "<yourname>-tf"
```

## Common problems

| Message | What to do |
|---|---|
| `terraform: command not found` | Run `source ~/.bashrc`. Still missing? Run Step 1 again. |
| `Required plugins are not installed` or `provider ... not available` | CloudShell restarted and emptied `/tmp`. Run `terraform init` again. |
| `no space left on device` | Run `df -h ~ /tmp` and tell your instructor. Delete old `.terraform` folders with `rm -rf ~/tf/*/.terraform`. |
| `BucketAlreadyExists` | You used `bucket` instead of `bucket_prefix`. |
| `Error acquiring the state lock` | Another `terraform` command is still running in this folder. Wait, or close the other tab. |

## Done when

You applied, changed and destroyed your bucket, `aws s3 ls` shows nothing of yours, and you can answer Questions 57 to 59.

## Submit in Google Classroom

Your answers to Questions 57 to 59.

---

Previous: [Homework 8](homework-08.md) · Next: [Lab 24](lab-24-a-web-server-as-code.md) · [All labs](../README.md)
