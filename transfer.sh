#!/bin/bash

# Unraid Server 47 to 48 Encrypted Backup Script
#
# This script tars a directory on the local server, encrypts it using OpenSSL
# (AES-256-CBC), and streams it directly to a remote server over SSH.
# It does NOT create a local temporary file, avoiding space issues on cache/array.
#
# PREREQUISITES:
# 1. SSH Key auth setup between servers (ssh-copy-id root@192.168.100.48)
# 2. A password file created at PASS_FILE location.
#

# basic config, you'll have to modify this

# Source Data
SOURCE_DIR="/mnt/disk1/backup"

# you will have to create this file/directory 
PASS_FILE="/boot/config/backup_pass.txt"

# Remote Server Details
REMOTE_USER="root"
REMOTE_IP="192.168.1.1"

# where the file lands
# make sure to see if disk1 or whatever has free space
REMOTE_DEST_DIR="/mnt/disk1/destination"

# Naming the backup file (includes date)
# enc for "encryption
DATE=$(date +%Y-%m-%d)
FILENAME="backup_47_${DATE}.tar.gz.enc"

# add some logging
LOG_FILE="/var/log/backup_script.log"

# --- Functions ---

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# --- Validation ---

if [ ! -f "$PASS_FILE" ]; then
    log "ERROR: Password file not found at $PASS_FILE. Aborting."
    exit 1
fi

if [ ! -d "$SOURCE_DIR" ]; then
    log "ERROR: source dir $SOURCE_DIR does not exist. Aborting."
    exit 1
fi

# Ensure remote directory exists
ssh -o ConnectTimeout=10 "$REMOTE_USER@$REMOTE_IP" "mkdir -p $REMOTE_DEST_DIR"
if [ $? -ne 0 ]; then
    log "could not connect check keys or dirs"
    exit 1
fi

# --- Execution ---

log "STARTING: Backup of $SOURCE_DIR to $REMOTE_IP:$REMOTE_DEST_DIR/$FILENAME"

# THE PIPELINE
# 1. tar -czf - : Create tarball, use gzip compression, output to stdout (-)
# 2. openssl enc : Encrypt using AES-256-CBC, salt, and passfile
# 3. ssh : Execute 'dd' on the remote side to catch the stream and write to disk
#    (We use 'dd' or 'cat' on remote side to simply write the stream to a file)

tar -czf - "$SOURCE_DIR" \
| openssl enc -aes-256-cbc -salt -pbkdf2 -pass file:"$PASS_FILE" \
| ssh "$REMOTE_USER@$REMOTE_IP" "cat > '$REMOTE_DEST_DIR/$FILENAME'"

# Capture exit code of the pipeline (specifically the ssh command)
STATUS=$?

if [ $STATUS -eq 0 ]; then
    log "SUCCESS: Backup transfer completed."
    
    # Optional: Remove backups older than 30 days on REMOTE server
    # ssh "$REMOTE_USER@$REMOTE_IP" "find '$REMOTE_DEST_DIR' -name 'backup_47_*.enc' -mtime +30 -delete"
else
    log "FAILURE: Backup pipeline failed with exit code $STATUS."
fi

exit $STATUS
