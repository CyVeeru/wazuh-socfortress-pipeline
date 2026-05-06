# 🛡️ Automated Enterprise SOC (Wazuh & SOCFortress)

This repository contains an advanced, fully automated DevSecOps deployment pipeline for a single-node Wazuh cluster (v4.9.0). It is engineered to provide a self-healing, "One-Click" deployment experience that automatically integrates SOCFortress Threat Intelligence rules and automatically enrolls the host machine as the first agent.

## ✨ Key Features & DevSecOps Engineering
- **Autonomous Troubleshooting:** Built-in cleanup phases that automatically detect and safely destroy corrupted ghost containers, lingering networks, and broken states from failed deployments.
- **Dynamic Port Isolation:** Bypasses Windows Hyper-V dynamic port reservation conflicts by systematically migrating default Wazuh internal ports (e.g., 55000 -> 45000).
- **Auto-Enrollment Pipeline:** The Windows deployment script not only deploys the cluster but silently installs and enrolls the local host machine, instantly populating the SOC with live telemetry.
- **Pre-Configured Threat Intel:** Natively injects SOCFortress rules and decoders via secure host-volume mounting, bypassing standard permission constraints.

## 🚀 Deployment Options

## 1. Custom Rules & Decoders
This repository has been configured to use the official **SOCFortress Rules**.
- All rules (`.xml` files) have been downloaded and placed in the `custom_rules/` folder.
- All specialized decoders (e.g. Sysmon, Yara, Auditd) have been placed in the `custom_decoders/` folder.
- We have also kept the sample `0100-custom_rules.xml` file.
- You can add as many `.xml` files here as needed. They will be automatically mapped to the Wazuh Manager upon deployment.

## 2. Deployment Options

### Option A: Windows (Docker Desktop)
If you are deploying locally on your Windows machine for testing/development using Docker Desktop (WSL2), use the PowerShell script.
1. Open PowerShell as Administrator.
2. Navigate to this directory.
3. Run the deployment script:
   ```powershell
   .\docker-deploy.ps1
   ```
4. Access the dashboard at `https://localhost:9443` (admin / SecretPassword).

### Option B: Linux Server (Docker)
If you are deploying on a Linux server that has Docker and Docker Compose installed.
1. Make the script executable: `chmod +x docker-deploy.sh`
2. Run the deployment script:
   ```bash
   ./docker-deploy.sh
   ```
3. Access the dashboard at `https://<server-ip>:9443` (admin / SecretPassword).

### Option C: Linux VPS (Native Installation)
If you are deploying on a fresh Linux VPS (Ubuntu/Debian/CentOS) without Docker and want a standard production Wazuh installation.
1. Make the script executable: `chmod +x linux-vps-deploy.sh`
2. Run as root:
   ```bash
   sudo ./linux-vps-deploy.sh
   ```
3. Passwords will be dynamically generated and printed to the terminal. Custom rules and decoders from `custom_rules/` and `custom_decoders/` will be automatically copied into `/var/ossec/etc/rules/` and `/var/ossec/etc/decoders/`.

## 3. Modifying Rules Post-Deployment
- **Docker Environments:** Any changes you make to the XML files inside the `custom_rules/` or `custom_decoders/` directory are actively mapped to the container. You just need to restart the manager container: `docker restart single-node-wazuh.manager-1`
- **Native VPS:** After modifying files in `custom_rules/` or `custom_decoders/`, manually copy them to `/var/ossec/etc/rules/` and `/var/ossec/etc/decoders/` and run `sudo systemctl restart wazuh-manager`.
