#!/bin/bash
# One-Click Wazuh Deployment Script for Linux (Docker)
set -e

WAZUH_VERSION="v4.9.0"

echo "====================================================="
echo -e "\e[36m   Wazuh One-Click Deployment (Linux Docker)       \e[0m"
echo "====================================================="
echo ""

# 1. Autonomous Troubleshooting & Cleanup
echo -e "\e[33m[1/7] Performing autonomous cleanup of ghost containers and corrupted files...\e[0m"
docker rm -f -v single-node-wazuh.manager-1 single-node-wazuh.indexer-1 single-node-wazuh.dashboard-1 single-node-generator-1 2>/dev/null || true
docker network rm single-node_default 2>/dev/null || true

# Ensure it's a valid clone
if [ -d "wazuh-docker" ] && [ ! -f "wazuh-docker/single-node/config/wazuh_dashboard/opensearch_dashboards.yml" ]; then
    echo -e "\e[31m      [!] Corrupted wazuh-docker directory detected. Removing...\e[0m"
    rm -rf wazuh-docker
fi

# 2. Clone the official Wazuh Docker repository
if [ ! -d "wazuh-docker" ]; then
    echo -e "\e[33m[2/7] Cloning Wazuh Docker repository ($WAZUH_VERSION)...\e[0m"
    git clone https://github.com/wazuh/wazuh-docker.git -b $WAZUH_VERSION
else
    echo -e "\e[32m[2/7] wazuh-docker directory already exists and looks valid. Skipping clone.\e[0m"
fi

cd wazuh-docker/single-node

# 3. Configure Unique Ports to prevent conflicts with existing Wazuh/Elastic deployments
echo -e "\e[33m[3/7] Configuring isolated ports to prevent conflicts...\e[0m"
sed -i -E 's/"[0-9]+:1514"/"11514:1514"/g' docker-compose.yml
sed -i -E 's/"[0-9]+:1515"/"11515:1515"/g' docker-compose.yml
sed -i -E 's/"[0-9]+:514\/udp"/"9514:514\/udp"/g' docker-compose.yml
sed -i -E 's/"[0-9]+:55000"/"45000:55000"/g' docker-compose.yml
sed -i -E 's/"[0-9]+:9200"/"19200:9200"/g' docker-compose.yml
sed -i -E 's/\b[0-9]+:5601\b/9443:5601/g' docker-compose.yml



# 3. Increase max_map_count (required by Elasticsearch/Wazuh Indexer)
echo -e "\e[33m[3/5] Setting vm.max_map_count for Docker/Elasticsearch...\e[0m"
if [ "$(sysctl -n vm.max_map_count)" -lt 262144 ]; then
    sudo sysctl -w vm.max_map_count=262144
    echo "vm.max_map_count=262144" | sudo tee -a /etc/sysctl.conf
fi
echo -e "\e[32m      vm.max_map_count configured.\e[0m"

# 5. Generate Certificates
echo -e "\e[33m[5/7] Generating Wazuh Indexer Certificates...\e[0m"
docker-compose -f generate-indexer-certs.yml run --rm generator

# 6. Update ossec.conf to read the new custom directories
echo -e "\e[33m[6/7] Registering custom directories in ossec.conf...\e[0m"
MANAGER_CONF="config/wazuh_cluster/wazuh_manager.conf"
if ! grep -q "custom_rules" "$MANAGER_CONF"; then
    sed -i '/<rule_dir>etc\/rules<\/rule_dir>/a \    <rule_dir>etc\/rules\/custom_rules<\/rule_dir>' "$MANAGER_CONF"
    sed -i '/<decoder_dir>etc\/decoders<\/decoder_dir>/a \    <decoder_dir>etc\/decoders\/custom_decoders<\/decoder_dir>' "$MANAGER_CONF"
fi

# 7. Start the Cluster
echo -e "\e[33m[7/7] Starting Wazuh Cluster in the background...\e[0m"
docker-compose up -d --remove-orphans

# 8. Inject Custom Rules and Decoders
echo -e "\e[33m      Injecting Custom Rules and Decoders into container...\e[0m"
sleep 15
docker-compose cp ../../custom_rules wazuh.manager:/var/ossec/etc/rules/
docker-compose cp ../../custom_decoders wazuh.manager:/var/ossec/etc/decoders/
docker-compose exec -T wazuh.manager chown -R wazuh:wazuh /var/ossec/etc/rules/custom_rules /var/ossec/etc/decoders/custom_decoders
docker-compose exec -T wazuh.manager chmod -R 750 /var/ossec/etc/rules/custom_rules /var/ossec/etc/decoders/custom_decoders

docker-compose restart wazuh.manager > /dev/null
echo -e "\e[32m      Rules and decoders injected successfully.\e[0m"

echo ""
echo "====================================================="
echo -e "\e[32mDeployment Initiated Successfully!\e[0m"
echo ""
echo "Wait a few minutes for the services to fully initialize."
echo "Access the Wazuh Dashboard at: https://localhost:9443"
echo "Default Credentials:"
echo "  Username: admin"
echo "  Password: SecretPassword"
echo ""
echo "Your custom rules and decoders have been successfully injected into the manager."
echo "====================================================="
