
---

````markdown
# Passwordless SSH Login: A to B

Set up passwordless SSH from machine A to machine B using SSH key authentication.

---

## Prerequisites
- SSH installed on both A and B
- SSH service running on B
- Usernames and IPs/hostnames known

---

## Step 1: Install SSH (A and B)

```bash
sudo apt update
sudo apt install openssh-client openssh-server -y
````

---

## Step 2: Start SSH service on B

```bash
sudo systemctl enable ssh
sudo systemctl start ssh
```

Check status:

```bash
sudo systemctl status ssh
```

---

## Step 3: Generate SSH key on A (if not already)

```bash
ssh-keygen -t rsa -N "" -f ~/.ssh/id_rsa
```

Check files:

```bash
ls ~/.ssh/id_rsa*
```

---

## Step 4: Copy public key from A to B

```bash
ssh-copy-id -o StrictHostKeyChecking=no user@B
```

Example:

```bash
ssh-copy-id -o StrictHostKeyChecking=no vagrant@192.168.56.11
```

---

## Step 5: Test passwordless SSH from A to B

```bash
ssh vagrant@192.168.56.11
```

You should be able to log in without entering a password.

---

## Step 6 (Optional): Verify permissions on B

```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/authorized_keys
```

---
