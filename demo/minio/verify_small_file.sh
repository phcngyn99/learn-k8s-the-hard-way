#!/bin/bash

# test_hello_txt_shards_dynamic.sh
# Full test to create and verify shard information for hello.txt in the cluster bucket of a MinIO cluster
# Cluster: 4 drives (node01:/minio/storage, node01:/mnt/disk2/minio/storage, node02:/minio/storage, node03:/minio/storage)
# Erasure Coding: 2 data shards, 2 parity shards (standardSCParity: 2)
# File: hello.txt (12 bytes, "Hello World\n"), data inlined in xl.meta files
# Creates cluster bucket and hello.txt if they don't exist
# Highlights each step with colored step name (green) and separates steps with "---"
# Shows folder paths and run commands for each inspection step
# Dynamically generates summary based on inspection step outputs

# ANSI color code for green
GREEN='\033[0;32m'
NC='\033[0m' # No Color

# Separator string
SEPARATOR="---"

# Arrays to store inspection results
declare -A SHARD_CONTENTS
declare -A DRIVE_ROLES

echo -e "${GREEN}=== Full Test: Creating and Verifying MinIO Shard Information for hello.txt ===${NC}"

# Step 1: Create cluster bucket if it doesn't exist
echo -e "\n${GREEN}Step 1: Ensuring cluster bucket exists${NC}"
echo "$SEPARATOR"
echo "Folder: (none, using mc commands)"
echo "Running: mc ls minio/cluster || mc mb minio/cluster"
if ! mc ls minio/cluster >/dev/null 2>&1; then
    mc mb minio/cluster
    if [ $? -eq 0 ]; then
        echo "Created bucket: cluster"
    else
        echo "Failed to create bucket: cluster"
        exit 1
    fi
else
    echo "Bucket cluster already exists"
fi

# Step 2: Create and upload hello.txt if it doesn't exist
echo -e "\n${GREEN}Step 2: Ensuring hello.txt exists in cluster bucket${NC}"
echo "$SEPARATOR"
echo "Folder: (local working directory for file creation)"
echo "Running: echo 'Hello World' > hello.txt && mc cp hello.txt minio/cluster/hello.txt"
if ! mc ls minio/cluster/hello.txt >/dev/null 2>&1; then
    echo "Hello World" > hello.txt
    mc cp hello.txt minio/cluster/hello.txt
    if [ $? -eq 0 ]; then
        echo "Uploaded hello.txt to cluster bucket"
    else
        echo "Failed to upload hello.txt"
        exit 1
    fi
else
    echo "hello.txt already exists in cluster bucket"
fi

# Step 3: Verify file presence and content
echo -e "\n${GREEN}Step 3: Checking file presence and content in cluster bucket${NC}"
echo "$SEPARATOR"
echo "Folder: (none, using mc commands)"
echo "Running: mc ls minio/cluster"
mc ls minio/cluster
echo "Running: mc cat minio/cluster/hello.txt"
mc cat minio/cluster/hello.txt

# Step 4: Check file metadata
echo -e "\n${GREEN}Step 4: Checking file metadata${NC}"
echo "$SEPARATOR"
echo "Folder: (none, using mc commands)"
echo "Running: mc stat minio/cluster/hello.txt --json"
mc stat minio/cluster/hello.txt --json

# Step 5: Inspect xl.meta on node01 (/minio/storage)
echo -e "\n${GREEN}Step 5: Inspecting xl.meta on node01 (/minio/storage)${NC}"
echo "$SEPARATOR"
echo "Folder: /minio/storage/cluster/hello.txt"
echo "Running: hexdump -C /minio/storage/cluster/hello.txt/xl.meta | grep -A 1 'x-minio-internal-inline-data'"
if [ -f /minio/storage/cluster/hello.txt/xl.meta ]; then
    hexdump -C /minio/storage/cluster/hello.txt/xl.meta | grep -A 1 "x-minio-internal-inline-data"
    echo "Running: strings /minio/storage/cluster/hello.txt/xl.meta | grep -E 'Hello|World'"
    SHARD_CONTENTS["node01:/minio/storage"]=$(strings /minio/storage/cluster/hello.txt/xl.meta | grep -E "Hello|World")
    if [ -n "${SHARD_CONTENTS["node01:/minio/storage"]}" ]; then
        DRIVE_ROLES["node01:/minio/storage"]="Data shard (${SHARD_CONTENTS["node01:/minio/storage"]})"
    else
        DRIVE_ROLES["node01:/minio/storage"]="Parity shard (no readable data)"
    fi
    echo "${SHARD_CONTENTS["node01:/minio/storage"]:-none}"
else
    echo "xl.meta not found in /minio/storage/cluster/hello.txt"
    DRIVE_ROLES["node01:/minio/storage"]="Not found"
fi

# Step 6: Inspect xl.meta on node01 (/mnt/disk2/minio/storage)
echo -e "\n${GREEN}Step 6: Inspecting xl.meta on node01 (/mnt/disk2/minio/storage)${NC}"
echo "$SEPARATOR"
echo "Folder: /mnt/disk2/minio/storage/cluster/hello.txt"
echo "Running: hexdump -C /mnt/disk2/minio/storage/cluster/hello.txt/xl.meta | grep -A 1 'x-minio-internal-inline-data'"
if [ -f /mnt/disk2/minio/storage/cluster/hello.txt/xl.meta ]; then
    hexdump -C /mnt/disk2/minio/storage/cluster/hello.txt/xl.meta | grep -A 1 "x-minio-internal-inline-data"
    echo "Running: strings /mnt/disk2/minio/storage/cluster/hello.txt/xl.meta | grep -E 'Hello|World'"
    SHARD_CONTENTS["node01:/mnt/disk2/minio/storage"]=$(strings /mnt/disk2/minio/storage/cluster/hello.txt/xl.meta | grep -E "Hello|World")
    if [ -n "${SHARD_CONTENTS["node01:/mnt/disk2/minio/storage"]}" ]; then
        DRIVE_ROLES["node01:/mnt/disk2/minio/storage"]="Data shard (${SHARD_CONTENTS["node01:/mnt/disk2/minio/storage"]})"
    else
        DRIVE_ROLES["node01:/mnt/disk2/minio/storage"]="Parity shard (no readable data)"
    fi
    echo "${SHARD_CONTENTS["node01:/mnt/disk2/minio/storage"]:-none}"
else
    echo "xl.meta not found in /mnt/disk2/minio/storage/cluster/hello.txt"
    DRIVE_ROLES["node01:/mnt/disk2/minio/storage"]="Not found"
fi

# Step 7: Inspect xl.meta on node02 (/minio/storage)
echo -e "\n${GREEN}Step 7: Inspecting xl.meta on node02 (/minio/storage)${NC}"
echo "$SEPARATOR"
echo "Folder: /minio/storage/cluster/hello.txt"
echo "Running: ssh vagrant@node02 'hexdump -C /minio/storage/cluster/hello.txt/xl.meta | grep -A 1 \"x-minio-internal-inline-data\"'"
SHARD_CONTENTS["node02:/minio/storage"]=$(ssh vagrant@node02 -q << 'EOF'
    if [ -f /minio/storage/cluster/hello.txt/xl.meta ]; then
        hexdump -C /minio/storage/cluster/hello.txt/xl.meta | grep -A 1 "x-minio-internal-inline-data"
        strings /minio/storage/cluster/hello.txt/xl.meta | grep -E "Hello|World"
    else
        echo "xl.meta not found in /minio/storage/cluster/hello.txt"
    fi
EOF
)
echo "${SHARD_CONTENTS["node02:/minio/storage"]}"
if echo "${SHARD_CONTENTS["node02:/minio/storage"]}" | grep -q "xl.meta not found"; then
    DRIVE_ROLES["node02:/minio/storage"]="Not found"
elif echo "${SHARD_CONTENTS["node02:/minio/storage"]}" | grep -qE "Hello|World"; then
    DATA=$(echo "${SHARD_CONTENTS["node02:/minio/storage"]}" | grep -E "Hello|World")
    DRIVE_ROLES["node02:/minio/storage"]="Data shard ($DATA)"
else
    DRIVE_ROLES["node02:/minio/storage"]="Parity shard (no readable data)"
fi

# Step 8: Inspect xl.meta on node03 (/minio/storage)
echo -e "\n${GREEN}Step 8: Inspecting xl.meta on node03 (/minio/storage)${NC}"
echo "$SEPARATOR"
echo "Folder: /minio/storage/cluster/hello.txt"
echo "Running: ssh vagrant@node03 'hexdump -C /minio/storage/cluster/hello.txt/xl.meta | grep -A 1 \"x-minio-internal-inline-data\"'"
SHARD_CONTENTS["node03:/minio/storage"]=$(ssh vagrant@node03 -q << 'EOF'
    if [ -f /minio/storage/cluster/hello.txt/xl.meta ]; then
        hexdump -C /minio/storage/cluster/hello.txt/xl.meta | grep -A 1 "x-minio-internal-inline-data"
        strings /minio/storage/cluster/hello.txt/xl.meta | grep -E "Hello|World"
    else
        echo "xl.meta not found in /minio/storage/cluster/hello.txt"
    fi
EOF
)
echo "${SHARD_CONTENTS["node03:/minio/storage"]}"
if echo "${SHARD_CONTENTS["node03:/minio/storage"]}" | grep -q "xl.meta not found"; then
    DRIVE_ROLES["node03:/minio/storage"]="Not found"
elif echo "${SHARD_CONTENTS["node03:/minio/storage"]}" | grep -qE "Hello|World"; then
    DATA=$(echo "${SHARD_CONTENTS["node03:/minio/storage"]}" | grep -E "Hello|World")
    DRIVE_ROLES["node03:/minio/storage"]="Data shard ($DATA)"
else
    DRIVE_ROLES["node03:/minio/storage"]="Parity shard (no readable data)"
fi

# Summary
echo -e "\n${GREEN}Summary${NC}"
echo "$SEPARATOR"
echo "Shard Distribution (based on inspection):"
for drive in "node01:/minio/storage" "node01:/mnt/disk2/minio/storage" "node02:/minio/storage" "node03:/minio/storage"; do
    echo "- $drive: ${DRIVE_ROLES[$drive]}"
done
echo "Note: Data is inlined in xl.meta files due to small file size (12 bytes), Threshold: 128 kib."