# Hyprland Lid State Poller Service

This guide outlines the steps to set up a systemd service that automatically disables or re-enables the internal display on a laptop when the lid is opened or closed in a **Hyprland** environment.

## Prerequisites

* Hyprland is already set up and running.
* You have `hyprctl` available for interacting with Hyprland.
* Systemd is being used for user-level services.

## Procedure

### 1. **Create the Lid State Script**

Create a script that monitors the lid state and enables/disables the internal monitor (`eDP-1`) based on whether the lid is opened or closed.

1. Create the script at `~/.config/hypr/scripts/lid.sh`:

   ```bash
   #!/usr/bin/env bash

   # Ensure the environment variable is set
   if [ -z "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
       export HYPRLAND_INSTANCE_SIGNATURE=$(hyprctl --version | grep -oP 'Signature: \K.+' | head -n 1)
   fi
   
   INTERNAL="eDP-1"
   sleep 1
   LID_STATE=$(awk '{print $2}' /proc/acpi/button/lid/LID/state)
   echo "Lid state: $LID_STATE"  # Log the lid state to the system journal or a file
   
   if [ "$LID_STATE" == "closed" ]; then
       # Disable internal display
       hyprctl keyword monitor "$INTERNAL, disable"
   else
       # Re-enable internal display with preferred mode and position
       hyprctl keyword monitor "$INTERNAL, preferred, auto, 1"
   fi
   ```

   * `hyprctl` commands are used to control the monitor state.
   * The `awk` command is used to read the lid state from `/proc/acpi/button/lid/LID/state`.

2. **Make the script executable**:

   ```bash
   chmod +x ~/.config/hypr/scripts/lid.sh
   ```

### 2. **Create a Systemd Service**

Create a `systemd` service to run the script when Hyprland is running, monitoring the lid state continuously.

1. Create the systemd service at `~/.config/systemd/user/lid-poll.service`:

   ```ini
   [Unit]
   Description=Hyprland lid state poller
   After=hyprland-session.target

   [Service]
   ExecStart=%h/.config/hypr/scripts/lid.sh
   Restart=always
   RestartSec=2
   Environment=DISPLAY=:0  # Optional, set this to match your display if needed
   Environment=HYPRLAND_INSTANCE_SIGNATURE=$HYPRLAND_INSTANCE_SIGNATURE  # Set the signature environment variable
   Environment=PATH=/usr/local/bin:/usr/bin:/bin:/opt/hyprland/bin  # Add hyprctl location if needed
   User=yourusername
   WorkingDirectory=%h/.config/hypr/scripts

   [Install]
   WantedBy=default.target
   ```

   * **Important**: Replace `yourusername` with your actual username.
   * Ensure `HYPRLAND_INSTANCE_SIGNATURE` is set correctly to connect to the Hyprland session. You can take the signature and replace it in your code.
   ```bash 
   echo $HYPRLAND_INSTANCE_SIGNATURE
   ```

2. **Reload systemd and enable the service**:

   ```bash
   systemctl --user daemon-reload
   systemctl --user enable lid-poll.service
   systemctl --user start lid-poll.service
   ```

### 3. **Verify the Setup**

1. **Check if the service is running**:

   ```bash
   systemctl --user status lid-poll.service
   ```

   This should show that the service is active and running.

2. **Check the logs** to verify that the script is executing as expected:

   ```bash
   journalctl --user -u lid-poll.service | tail -20
   ```

   You should see entries like:

   ```bash
   Lid state detected: open
   ```

   If the script is working correctly, you should see the lid state (`open` or `closed`) logged in the output.

### 4. **Troubleshooting**

If you encounter issues, here are some troubleshooting tips:

1. **Check permissions**: Ensure the user running the systemd service has access to `/proc/acpi/button/lid/LID/state` and Hyprland’s socket.

   * You can check the permissions of `/proc/acpi/button/lid/LID/state` with:

     ```bash
     ls -l /proc/acpi/button/lid/LID/state
     ```

2. **Ensure Hyprland is running**: The service requires that Hyprland is fully initialized and the correct socket is available. If you see `Couldn't connect to /run/user/1000/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket.sock`, this likely means the `HYPRLAND_INSTANCE_SIGNATURE` variable is not set correctly.

   * Set the `HYPRLAND_INSTANCE_SIGNATURE` in the systemd service manually as shown above.

3. **Increase sleep time**: If Hyprland takes longer to initialize, increase the sleep time in the script:

   ```bash
   sleep 5  # Increase sleep to ensure the system is fully initialized
   ```

4. **Log the output**: Add logging to the script to capture the lid state and any errors.

   ```bash
   echo "Lid state file contents: $(cat /proc/acpi/button/lid/LID/state)" >> /home/yourusername/lid-poll.log
   ```

5. **Check the socket**: If the socket path is incorrect, make sure it's the correct path for your user. It typically resides in `/run/user/<uid>/hypr/`.

---

### Conclusion

You have successfully set up a systemd service to monitor the lid state and automatically disable/re-enable the internal monitor on a **Hyprland** setup. This ensures that when the lid is closed, the monitor is turned off, and when the lid is opened, it’s re-enabled automatically.

---

### Additional Notes

* If you modify the script or service, remember to **reload systemd** and **restart the service** to apply changes.
* If you ever need to stop or disable the service, use the following commands:

  ```bash
  systemctl --user stop lid-poll.service
  systemctl --user disable lid-poll.service
  ```

---
