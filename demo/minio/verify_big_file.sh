#!/bin/bash

GREEN='\033[0;32m'
NC='\033[0m'
SEPARATOR="---"

echo -e "${GREEN}=== Checking Storage Sizes for 10mb.txt part.* Files ===${NC}"

check_local() {
    local step="$1"
    local path="$2"
    echo -e "\n${GREEN}${step}${NC}"
    echo "$SEPARATOR"
    echo "Command: stat -c %s ${path}/*/part.*"
    size=$(stat -c %s ${path}/*/part.* 2>/dev/null)
    mib=$(echo "scale=2; $size/1048576" | bc)
    echo "Size: $size bytes (~$mib MiB)"
}

check_remote() {
    local step="$1"
    local host="$2"
    local path="$3"
    echo -e "\n${GREEN}${step}${NC}"
    echo "$SEPARATOR"
    echo "Command: ssh vagrant@${host} \"stat -c %s ${path}/*/part.*\""
    size=$(ssh -o LogLevel=ERROR vagrant@$host "stat -c %s ${path}/*/part.*" 2>/dev/null)
    mib=$(echo "scale=2; $size/1048576" | bc)
    echo "Size: $size bytes (~$mib MiB)"
}

# node01 local drives
check_local "Step 1: node01 /minio/storage"           "/minio/storage/cluster/10mb.txt"
check_local "Step 2: node01 /mnt/disk2/minio/storage" "/mnt/disk2/minio/storage/cluster/10mb.txt"

# node02 / node03
check_remote "Step 3: node02" "node02" "/minio/storage/cluster/10mb.txt"
check_remote "Step 4: node03" "node03" "/minio/storage/cluster/10mb.txt"
