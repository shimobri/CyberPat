#!/bin/bash


set -uo pipefail

configure_seafile() {
    if [ ! -d /opt/seafile ]; then
        echo "Seafile is not installed at /opt/seafile -- nothing to do."
        return
    fi

    echo "Configuring Seafile..."

    SEAHUB_SETTINGS=$(find /opt/seafile -maxdepth 4 -name "seahub_settings.py" 2>/dev/null | head -1)
    if [ -z "$SEAHUB_SETTINGS" ]; then
        echo "[WARN] Could not locate seahub_settings.py under /opt/seafile -- skipping Seahub config."
    else
        sudo cp "$SEAHUB_SETTINGS" "${SEAHUB_SETTINGS}.bak.$(date +%F_%T)"

        if ! grep -q "SESSION_COOKIE_SECURE" "$SEAHUB_SETTINGS"; then
            sudo tee -a "$SEAHUB_SETTINGS" > /dev/null <<'EOL'

# --- CIS hardening add-on (appended, not replacing existing settings) ---
SESSION_COOKIE_HTTPONLY = True
SESSION_COOKIE_SECURE = True
CSRF_COOKIE_SECURE = True
PASSWORD_MIN_LENGTH = 14
PASSWORD_STRENGTH_LEVEL = 3
ENABLE_SIGNUP = False
LOGIN_ATTEMPT_LIMIT = 5
FREEZE_USER_ON_LOGIN_FAILED = False
EOL
        fi
        sudo chmod 600 "$SEAHUB_SETTINGS"
        sudo chown root:root "$SEAHUB_SETTINGS" 2>/dev/null
    fi

    SEAFILE_CONF=$(find /opt/seafile -maxdepth 4 -name "seafile.conf" 2>/dev/null | head -1)
    if [ -n "$SEAFILE_CONF" ]; then
        sudo cp "$SEAFILE_CONF" "${SEAFILE_CONF}.bak.$(date +%F_%T)"
        if ! grep -q "enable_access_log" "$SEAFILE_CONF"; then
            sudo tee -a "$SEAFILE_CONF" > /dev/null <<'EOL'

[fileserver]
enable_access_log = true
EOL
        fi
        sudo chmod 600 "$SEAFILE_CONF"
    fi

    # FIX: original never restarted anything, so none of these settings
    # would take effect until the next manual restart. Restart if we can
    # find how this instance is being run.
    if systemctl list-unit-files 2>/dev/null | grep -q '^seafile.service'; then
        sudo systemctl restart seafile
        sudo systemctl restart seahub 2>/dev/null
        echo "[OK] Seafile/Seahub restarted via systemd."
    elif [ -x /opt/seafile/seafile-server-latest/seafile.sh ]; then
        echo "[NOTE] No systemd unit found. Restart manually as the seafile user, e.g.:"
        echo "  /opt/seafile/seafile-server-latest/seafile.sh restart"
        echo "  /opt/seafile/seafile-server-latest/seahub.sh restart"
    fi
}

configure_seafile

