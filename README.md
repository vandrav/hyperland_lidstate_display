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


