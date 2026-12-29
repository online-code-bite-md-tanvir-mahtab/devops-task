# Health script

    ./scripts/system_health.sh --help
    ./scripts/system_health.sh --disk 80 --cpu 90 --mem 85 --json

## systemd (run from the repository root)
    sudo install -m 755 scripts/system_health.sh /usr/local/bin/
    sudo cp scripts/systemd/system-health.* /etc/systemd/system/
    sudo systemctl daemon-reload
    sudo systemctl enable --now system-health.timer

## cron alternative (root crontab, after the install line above)
    */5 * * * * /usr/local/bin/system_health.sh --json --log /var/log/system-health/health_log.txt >/dev/null 2>&1
