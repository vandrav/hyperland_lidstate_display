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
