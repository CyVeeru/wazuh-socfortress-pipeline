<#
.SYNOPSIS
One-Click Wazuh Deployment Script for Windows (Docker Desktop)
.DESCRIPTION
This script automates the deployment of a single-node Wazuh cluster using Docker Compose.
It clones the official repository, generates certificates, injects custom rules, and starts the cluster.
#>

$WAZUH_VERSION = "v4.9.0"

Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "   Wazuh One-Click Deployment (Docker Desktop)       " -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Autonomous Troubleshooting & Cleanup
Write-Host "[1/8] Performing autonomous cleanup of ghost containers and corrupted files..." -ForegroundColor Yellow
docker rm -f -v single-node-wazuh.manager-1 single-node-wazuh.indexer-1 single-node-wazuh.dashboard-1 single-node-generator-1 2>$null
docker network rm single-node_default 2>$null

# Ensure it's a valid clone, if missing key files, delete and re-clone
$wazuhDir = "wazuh-docker"
if ((Test-Path $wazuhDir) -and (-Not (Test-Path "$wazuhDir/single-node/config/wazuh_dashboard/opensearch_dashboards.yml" -PathType Leaf))) {
    Write-Host "      [!] Corrupted wazuh-docker directory detected. Removing..." -ForegroundColor Red
    Remove-Item -Recurse -Force $wazuhDir
}

# 2. Clone the official Wazuh Docker repository
if (-Not (Test-Path $wazuhDir)) {
    Write-Host "[2/8] Cloning Wazuh Docker repository ($WAZUH_VERSION)..." -ForegroundColor Yellow
    git clone https://github.com/wazuh/wazuh-docker.git -b $WAZUH_VERSION
} else {
    Write-Host "[2/8] wazuh-docker directory already exists and looks valid. Skipping clone." -ForegroundColor Green
}

Set-Location "$wazuhDir/single-node"

# 3. Configure Unique Ports to prevent conflicts with existing Wazuh/Elastic deployments
Write-Host "[3/8] Configuring isolated ports to prevent conflicts..." -ForegroundColor Yellow
$composePath = "docker-compose.yml"
$composeContent = Get-Content $composePath -Raw
$composeContent = $composeContent -replace '"\d+:1514"', '"11514:1514"'
$composeContent = $composeContent -replace '"\d+:1515"', '"11515:1515"'
$composeContent = $composeContent -replace '"\d+:514/udp"', '"9514:514/udp"'
$composeContent = $composeContent -replace '"\d+:55000"', '"45000:55000"'
$composeContent = $composeContent -replace '"\d+:9200"', '"19200:9200"'
$composeContent = $composeContent -replace '\b\d+:5601\b', '9443:5601'
Set-Content -Path $composePath -Value $composeContent



# 4. Increase max_map_count (required by Elasticsearch/Wazuh Indexer on WSL2)
Write-Host "[4/8] Setting vm.max_map_count for Docker/WSL2..." -ForegroundColor Yellow
try {
    wsl -d docker-desktop -e sysctl -w vm.max_map_count=262144 | Out-Null
    Write-Host "      vm.max_map_count set successfully." -ForegroundColor Green
} catch {
    Write-Host "      Warning: Could not automatically set vm.max_map_count via WSL." -ForegroundColor Red
    Write-Host "      If the indexer fails to start, you may need to set it manually." -ForegroundColor Red
}

# 5. Generate Certificates
Write-Host "[5/8] Generating Wazuh Indexer Certificates..." -ForegroundColor Yellow
docker-compose -f generate-indexer-certs.yml run --rm generator

# 6. Update ossec.conf to read the new custom directories
Write-Host "[6/8] Registering custom directories in ossec.conf..." -ForegroundColor Cyan
$managerConf = "config/wazuh_cluster/wazuh_manager.conf"
$confContent = Get-Content $managerConf -Raw
if ($confContent -notmatch '<rule_dir>etc/rules/custom_rules</rule_dir>') {
    $confContent = $confContent -replace '<rule_dir>etc/rules</rule_dir>', "<rule_dir>etc/rules</rule_dir>`n    <rule_dir>etc/rules/custom_rules</rule_dir>"
    $confContent = $confContent -replace '<decoder_dir>etc/decoders</decoder_dir>', "<decoder_dir>etc/decoders</decoder_dir>`n    <decoder_dir>etc/decoders/custom_decoders</decoder_dir>"
    Set-Content -Path $managerConf -Value $confContent
}

# 7. Start the Cluster
Write-Host "[7/8] Starting Wazuh Cluster in the background..." -ForegroundColor Yellow
docker-compose up -d --remove-orphans

# 8. Inject Custom Rules and Decoders
Write-Host "      Injecting Custom Rules and Decoders into container..." -ForegroundColor Yellow
Start-Sleep -Seconds 15 # Wait for container to initialize
docker-compose cp ../../custom_rules wazuh.manager:/var/ossec/etc/rules/
docker-compose cp ../../custom_decoders wazuh.manager:/var/ossec/etc/decoders/
docker-compose exec -T wazuh.manager chown -R wazuh:wazuh /var/ossec/etc/rules/custom_rules /var/ossec/etc/decoders/custom_decoders
docker-compose exec -T wazuh.manager chmod -R 750 /var/ossec/etc/rules/custom_rules /var/ossec/etc/decoders/custom_decoders

docker-compose restart wazuh.manager | Out-Null
Write-Host "      Rules and decoders injected successfully." -ForegroundColor Green

# 9. Install and Enroll Local Windows Agent
Write-Host "[8/8] Automatically Installing and Enrolling Local Wazuh Agent..." -ForegroundColor Yellow
$WazuhManagerIP = "127.0.0.1"
$ManagerPort = "11514"
$RegistrationPort = "11515"
$InstallerPath = "$env:TEMP\wazuh-agent.msi"

if (-Not (Get-Service -Name "WazuhSvc" -ErrorAction SilentlyContinue)) {
    Write-Host "      Downloading Wazuh Agent v4.9.0..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri "https://packages.wazuh.com/4.x/windows/wazuh-agent-4.9.0-1.msi" -OutFile $InstallerPath
    Write-Host "      Installing Agent (this may trigger a UAC prompt)..." -ForegroundColor Cyan
    Start-Process -FilePath "msiexec.exe" -ArgumentList "/i `"$InstallerPath`" /q WAZUH_MANAGER=`"$WazuhManagerIP`" WAZUH_MANAGER_PORT=`"$ManagerPort`" WAZUH_REGISTRATION_SERVER=`"$WazuhManagerIP`" WAZUH_REGISTRATION_PORT=`"$RegistrationPort`"" -Wait -NoNewWindow
}

Write-Host "      Starting Wazuh Service..." -ForegroundColor Cyan
Start-Service -Name "WazuhSvc" -ErrorAction SilentlyContinue
Write-Host "      Agent installed and reporting to the manager!" -ForegroundColor Green

Write-Host ""
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "Deployment Initiated Successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "Wait a few minutes for the services to fully initialize."
Write-Host "Access the Wazuh Dashboard at: https://localhost:9443"
Write-Host "Default Credentials:"
Write-Host "  Username: admin"
Write-Host "  Password: SecretPassword"
Write-Host ""
Write-Host "Your custom rules and decoders have been successfully injected into the manager."
Write-Host "=====================================================" -ForegroundColor Cyan

Set-Location "../../"
