# 🌙 Hyprland Lid State Poller Service

This guide explains how to set up a **systemd user service** that automatically disables or re-enables your laptop’s internal display (`eDP-1`) when the lid is closed or opened — tailored for **Hyprland (Wayland)** environments.

---

## 🧩 Prerequisites

- Hyprland is installed and running under your user session.  
- `hyprctl` is available in your `$PATH`.  
- Your system uses **systemd user services** (default on most distros).  

---

## ⚙️ Setup Procedure

### 1. **Create the Lid Handler Script**

This script enables or disables the internal display based on the lid state.

**Path:** `~/.config/hypr/scripts/lid.sh`

```bash
#!/usr/bin/env bash

# Ensure Hyprland instance signature exists
if [ -z "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
    export HYPRLAND_INSTANCE_SIGNATURE=$(hyprctl --version | grep -oP 'Signature: \K.+' | head -n 1)
fi

INTERNAL="eDP-1"
sleep 1
LID_STATE=$(awk '{print $2}' /proc/acpi/button/lid/LID/state)

echo "$(date): Lid state detected as $LID_STATE" >> /tmp/lid-debug.log

if [ "$LID_STATE" == "closed" ]; then
    # Disable internal display
    hyprctl keyword monitor "$INTERNAL, disable"
else
    # Re-enable internal display with preferred mode and position
    hyprctl keyword monitor "$INTERNAL, preferred, auto, 1"
fi
````

**Make it executable:**

```bash
chmod +x ~/.config/hypr/scripts/lid.sh
```

---

### 2. **Create the Lid Poller Script**

This continuously monitors the lid state and runs `lid.sh` whenever the state changes.

**Path:** `~/.config/hypr/scripts/lid-poll.sh`

```bash
#!/usr/bin/env bash
# Polls lid state and calls lid.sh when it changes

LIDFILE=$(ls /proc/acpi/button/lid/*/state 2>/dev/null | head -n1)
LAST=""

while true; do
    if [ -n "$LIDFILE" ]; then
        STATE=$(awk '{print $2}' "$LIDFILE")
    else
        STATE="unknown"
    fi

    if [ "$STATE" != "$LAST" ]; then
        echo "$(date): Lid changed to $STATE" >> /tmp/lid-debug.log
        ~/.config/hypr/scripts/lid.sh
        LAST="$STATE"
    fi

    sleep 1
done
```

**Make it executable:**

```bash
chmod +x ~/.config/hypr/scripts/lid-poll.sh
```

---

### 3. **Create the Systemd User Service**

This service runs the poller continuously in the background while Hyprland is active.

**Path:** `~/.config/systemd/user/lid-poll.service`

```ini
[Unit]
Description=Hyprland lid state poller
After=graphical-session.target hyprland-session.target
PartOf=hyprland-session.target

[Service]
Environment=XDG_RUNTIME_DIR=%t
ExecStart=%h/.config/hypr/scripts/lid-poll.sh
Restart=always
RestartSec=2
StandardOutput=append:/tmp/lid-poll.log
StandardError=append:/tmp/lid-poll.log

[Install]
WantedBy=hyprland-session.target
```

---

### 4. **Enable and Start the Service**

Reload systemd and enable the service:

```bash
systemctl --user daemon-reload
systemctl --user enable --now lid-poll.service
```

Verify that it’s active:

```bash
systemctl --user status lid-poll.service
```

You should see something like:

```
Active: active (running)
```

---

### 5. **Verify It Works**

1. Monitor logs in real time:

   ```bash
   tail -f /tmp/lid-debug.log
   ```

2. Close and reopen your laptop lid — you should see output similar to:

   ```
   Sat Oct 18 23:12:44 UTC 2025: Lid changed to closed
   Sat Oct 18 23:12:46 UTC 2025: Lid state detected as closed
   Sat Oct 18 23:12:49 UTC 2025: Lid changed to open
   Sat Oct 18 23:12:50 UTC 2025: Lid state detected as open
   ```

3. Your internal display (`eDP-1`) should disable when closed and re-enable when reopened. 🎉

---

## 🧰 Troubleshooting

If the service doesn’t react when closing the lid:

### 1. Check permissions

```bash
cat /proc/acpi/button/lid/*/state
```

If you can read it as your user, permissions are fine.

### 2. Verify the service is running

```bash
systemctl --user status lid-poll.service
```

### 3. Check logs

```bash
tail -f /tmp/lid-poll.log
```

### 4. Ensure Hyprland is running

The service requires `hyprctl` to connect to a running Hyprland instance.

### 5. Increase startup delay

If Hyprland initializes slowly, increase the sleep delay in `lid.sh`, e.g.:

```bash
sleep 5
```

---

## 🧼 Maintenance

Stop or disable the service:

```bash
systemctl --user stop lid-poll.service
systemctl --user disable lid-poll.service
```

After modifying any scripts or service files, reload and restart:

```bash
systemctl --user daemon-reload
systemctl --user restart lid-poll.service
```


Here is your complete, updated procedure using the final "hybrid polling" script we built.

It's been updated to use a single script, a single service, and the correct `hyprctl keyword monitor` commands to fully disable the display.

-----

### 🌙 Hyprland Lid State Handler Service

This guide explains how to set up a systemd user service that automatically **disables (removes from layout)** or re-enables your laptop’s internal display when the lid is closed or opened. It's tailored for Hyprland and uses a reliable polling method.

### 🧩 Prerequisites

  * Hyprland is installed and running under your user session.
  * `hyprctl` is available in your `$PATH`.
  * Your system uses `systemd` user services.
  * Your system's lid state can be read from `/proc/acpi/button/lid/LID/state`.

### ⚙️ Setup Procedure

#### 1\. Configure `systemd-logind` to Ignore the Lid

First, we must prevent `systemd` from trying to suspend or manage the lid itself. Our script needs to be in full control.

1.  Edit the configuration file:
    ```bash
    sudo nano /etc/systemd/logind.conf
    ```
2.  Find the line `HandleLidSwitch=...`.
3.  Uncomment it (remove the `#`) and set it to `ignore`:
    ```ini
    HandleLidSwitch=ignore
    ```
4.  Save the file and restart the `systemd-logind` service to apply the change:
    ```bash
    sudo systemctl restart systemd-logind.service
    ```

-----

#### 2\. Create the Lid Handler Script

This single script waits for Hyprland to be ready, finds your monitor, and then continuously polls the lid state, running the correct `hyprctl` command when the state changes.

**Path:** `~/.config/hypr/scripts/lid-handler.sh`

```bash
#!/usr/bin/env bash
#
# Hybrid Polling Script (using 'keyword monitor' method)
#
# 1. Waits for Hyprland to be ready.
# 2. Finds the internal monitor.
# 3. Polls /proc/acpi/button/lid/LID/state once per second.

LOG_FILE="/tmp/lid-handler.log"

log() {
    echo "$(date): $1" >> "$LOG_FILE"
}

log "Lid handler service starting (polling, keyword mode)..."

# --- Wait for Hyprland to be ready ---
i=0
while [ $i -lt 10 ]; do
    if [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
        log "Hyprland signature found. Proceeding."
        break
    else
        if [ -f "/tmp/hyprland-xdg-portal-$USER.env" ]; then
            source "/tmp/hyprland-xdg-portal-$USER.env"
        fi
    fi
    sleep 1
    i=$((i+1))
done

if [ $i -eq 10 ]; then
    log "Hyprland signature not found after 10s. Exiting."
    exit 1
fi

# --- Find internal monitor ---
INTERNAL=$(hyprctl monitors | grep -E 'Monitor eDP-|Monitor LVDS-' | awk '{print $2}')
if [ -z "$INTERNAL" ]; then
    log "Could not find internal monitor. Exiting."
    exit 1
fi
log "Found internal monitor: $INTERNAL"

# --- Polling Loop ---
LAST_STATE=""
while true; do
    LID_STATE=$(awk '{print $2}' /proc/acpi/button/lid/LID/state)

    if [ "$LID_STATE" != "$LAST_STATE" ]; then
        log "Lid state changed to: $LID_STATE"
        
        # --- Use 'keyword monitor' to add/remove from layout ---
        if [ "$LID_STATE" == "closed" ]; then
            hyprctl keyword monitor "$INTERNAL, disable"
        elif [ "$LID_STATE" == "open" ]; then
            # Re-enable with preferred mode, auto position, scale 1
            hyprctl keyword monitor "$INTERNAL, preferred, auto, 1"
        fi
        # --- END OF CHANGE ---
        
        LAST_STATE="$LID_STATE"
    fi
    
    sleep 1 # Poll every second
done
```

**Make it executable:**

```bash
chmod +x ~/.config/hypr/scripts/lid-handler.sh
```

-----

#### 3\. Create the Systemd User Service

This service runs your handler script continuously in the background while your graphical session is active.

**Path:** `~/.config/systemd/user/lid-handler.service`

```ini
[Unit]
Description=Hyprland lid state handler (polling)
# Wait for the graphical session to be fully up
After=graphical-session.target
PartOf=graphical-session.target

[Service]
ExecStart=%h/.config/hypr/scripts/lid-handler.sh
Restart=always
RestartSec=2

[Install]
# Hook into the graphical session
WantedBy=graphical-session.target
```

-----

#### 4\. Enable and Start the Service

Reload `systemd` and enable the new service to start on login.

1.  Reload the `systemd --user` daemon:
    ```bash
    systemctl --user daemon-reload
    ```
2.  Enable the service to start at login:
    ```bash
    systemctl --user enable lid-handler.service
    ```
3.  Start the service right now:
    ```bash
    systemctl --user start lid-handler.service
    ```

-----

#### 5\. Verify It Works

1.  **Check the service status:**

    ```bash
    systemctl --user status lid-handler.service
    ```

    You should see `Active: active (running)`.

2.  **Monitor logs in real time:**

    ```bash
    tail -f /tmp/lid-handler.log
    ```

    You should see lines like `Found internal monitor: eDP-1`.

3.  **Test it\!**
    Close and reopen your laptop lid. You should see new lines appear in the log:

    ```
    ... Lid state changed to: closed
    ... Lid state changed to: open
    ```

    Your internal display should now be fully removed from your layout when closed and re-added when opened. 🎉

-----

### 🧰 Troubleshooting

If the service fails or doesn't react:

  * **Check the service status** for `failed` or `inactive (dead)`:
    ```bash
    systemctl --user status lid-handler.service
    ```
  * **Read the `systemd` log** for service errors (like syntax issues or crashes):
    ```bash
    journalctl --user -u lid-handler.service -b
    ```
  * **Read the script's log** for logic errors (like "monitor not found"):
    ```bash
    cat /tmp/lid-handler.log
    ```
  * **Check `logind.conf`:** Ensure `HandleLidSwitch=ignore` is set and you restarted the `systemd-logind` service.

### 🧼 Maintenance

  * **Stop or disable the service:**
    ```bash
    systemctl --user stop lid-handler.service
    systemctl --user disable lid-handler.service
    ```
  * **After modifying any scripts or service files, reload and restart:**
    ```bash
    systemctl --user daemon-reload
    systemctl --user restart lid-handler.service
    ```
