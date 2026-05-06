#!/bin/bash
# One-Click Wazuh Native Installation for Linux VPS (Ubuntu/CentOS/Debian)
# This uses the official unattended installer.
set -e

echo "====================================================="
echo -e "\e[36m   Wazuh One-Click Native Deployment (Linux VPS)   \e[0m"
echo "====================================================="
echo ""

if [ "$EUID" -ne 0 ]; then
  echo -e "\e[31mPlease run this script as root (sudo ./linux-vps-deploy.sh)\e[0m"
  exit 1
fi

# 1. Download official installation script and config
echo -e "\e[33m[1/4] Downloading Wazuh unattended installer...\e[0m"
curl -sO https://packages.wazuh.com/4.9/wazuh-install.sh
curl -sO https://packages.wazuh.com/4.9/config.yml

# 2. Run the installation
echo -e "\e[33m[2/4] Running unattended installation. This may take 5-15 minutes...\e[0m"
bash ./wazuh-install.sh -a | tee wazuh-install-output.log

# 3. Inject Custom Rules and Decoders
echo -e "\e[33m[3/4] Injecting custom rules and decoders...\e[0m"
if [ -d "custom_rules" ]; then
    cp custom_rules/*.xml /var/ossec/etc/rules/
    chown wazuh:wazuh /var/ossec/etc/rules/*.xml
    chmod 660 /var/ossec/etc/rules/*.xml
    echo -e "\e[32m      Custom rules copied to /var/ossec/etc/rules/\e[0m"
else
    echo -e "\e[31m      Warning: 'custom_rules' directory not found locally. Skipping.\e[0m"
fi

if [ -d "custom_decoders" ]; then
    cp custom_decoders/*.xml /var/ossec/etc/decoders/
    chown wazuh:wazuh /var/ossec/etc/decoders/*.xml
    chmod 660 /var/ossec/etc/decoders/*.xml
    echo -e "\e[32m      Custom decoders copied to /var/ossec/etc/decoders/\e[0m"
fi

# 4. Restart Wazuh Manager to apply rules
echo -e "\e[33m[4/4] Restarting Wazuh Manager...\e[0m"
systemctl restart wazuh-manager

echo ""
echo "====================================================="
echo -e "\e[32mNative VPS Deployment Completed!\e[0m"
echo ""
echo "Admin passwords have been saved to 'wazuh-install-files.tar'."
echo "To view your dashboard password, run:"
echo "tar -O -xvf wazuh-install-files.tar wazuh-install-files/wazuh-passwords.txt"
echo "====================================================="
