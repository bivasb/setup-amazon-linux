#!/bin/bash

# Amazon Linux EC2 Setup Script
# Sets up: Git, Node.js 20, npm, Apache, Reverse Proxy, PM2, SSL
# Usage: bash setup-amazon-linux.sh app.example.com

set -e  # Exit on error

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check if domain and port are provided
if [ $# -lt 2 ]; then
    echo -e "${RED}Error: Please provide domain name and port number${NC}"
    echo "Usage: bash setup-amazon-linux.sh app.example.com 3001"
    exit 1
fi

DOMAIN=$1
PORT=$2
EMAIL="${CERTBOT_EMAIL:?Set CERTBOT_EMAIL to your own certificate contact email}"  # Change this to your email for Let's Encrypt

# Validate port number
if ! [[ "$PORT" =~ ^[0-9]+$ ]] || [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
    echo -e "${RED}Error: Invalid port number. Must be between 1 and 65535${NC}"
    exit 1
fi

echo -e "${GREEN}Starting setup for domain: $DOMAIN on port: $PORT${NC}"

# Update system
echo -e "${YELLOW}Updating system packages...${NC}"
sudo yum update -y

# Install python and pip
sudo yum install python3 python3-pip -y

#Install docker 


# Install Git
echo -e "${YELLOW}Installing Git...${NC}"
sudo yum install git -y
git --version

# Install development tools
echo -e "${YELLOW}Installing development tools...${NC}"
sudo yum groupinstall "Development Tools" -y
sudo yum install gcc-c++ make -y

# Install Node.js 20 via NVM
echo -e "${YELLOW}Installing NVM and Node.js 20...${NC}"
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.0/install.sh | bash

# Load NVM
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"

# Install Node.js 20
nvm install 20
nvm use 20
nvm alias default 20

# Verify installation
node --version
npm --version

# Install PM2 globally
echo -e "${YELLOW}Installing PM2...${NC}"
npm install -g pm2

# Install Apache
echo -e "${YELLOW}Installing Apache httpd...${NC}"
sudo yum install httpd -y
sudo systemctl enable httpd

# Install mod_ssl for HTTPS
echo -e "${YELLOW}Installing mod_ssl...${NC}"
sudo yum install mod_ssl -y

# Create Apache configuration for the domain (HTTP only for now)
echo -e "${YELLOW}Creating Apache virtual host configuration (HTTP only)...${NC}"
sudo tee /etc/httpd/conf.d/${DOMAIN}.conf > /dev/null <<EOF
<VirtualHost *:80>
    ServerName ${DOMAIN}
    DocumentRoot /var/www/html

    # Allow Let's Encrypt verification
    <Directory /var/www/html/.well-known>
        Require all granted
    </Directory>

    # Proxy everything except .well-known to the backend
    <LocationMatch "^/(?!\.well-known)">
        ProxyPass http://localhost:${PORT}/
        ProxyPassReverse http://localhost:${PORT}/
        ProxyPreserveHost On
    </LocationMatch>

    # WebSocket support
    RewriteEngine On
    RewriteCond %{HTTP:Upgrade} =websocket [NC]
    RewriteRule ^/(?!\.well-known)(.*) ws://localhost:${PORT}/\$1 [P,L]

    # Proxy timeouts
    ProxyTimeout 600

    # Logging
    ErrorLog /var/log/httpd/${DOMAIN}-error.log
    CustomLog /var/log/httpd/${DOMAIN}-access.log combined
</VirtualHost>
EOF

# Install Certbot for Let's Encrypt SSL
echo -e "${YELLOW}Installing Certbot...${NC}"
sudo yum install -y augeas-libs certbot python3-certbot-apache

# Create symlink for certbot (Amazon Linux installs it as certbot-3)
sudo ln -sf /usr/bin/certbot-3 /usr/bin/certbot

# Configure firewall
echo -e "${YELLOW}Configuring firewall...${NC}"
# Check if firewalld is installed and running
if systemctl is-active --quiet firewalld; then
    sudo firewall-cmd --permanent --add-service=http
    sudo firewall-cmd --permanent --add-service=https
    sudo firewall-cmd --permanent --add-port=${PORT}/tcp
    sudo firewall-cmd --reload
else
    echo "Firewalld not running, skipping firewall configuration"
fi

# Create application directory
echo -e "${YELLOW}Creating application directory...${NC}"
mkdir -p ~/apps
cd ~/apps

# Create a sample Node.js app for testing
echo -e "${YELLOW}Creating sample Node.js application...${NC}"
cat > ~/apps/test-server.js << EOF
const http = require('http');
const PORT = ${PORT};

const server = http.createServer((req, res) => {
    res.writeHead(200, { 'Content-Type': 'text/html' });
    res.end(\`
        <html>
            <body>
                <h1>Node.js Server Running!</h1>
                <p>Domain: \${req.headers.host}</p>
                <p>Port: ${PORT}</p>
                <p>Time: \${new Date().toISOString()}</p>
            </body>
        </html>
    \`);
});

server.listen(PORT, () => {
    console.log(\`Server running on port ${PORT}\`);
});
EOF

# Create PM2 ecosystem file
echo -e "${YELLOW}Creating PM2 ecosystem file...${NC}"
cat > ~/apps/ecosystem.config.js << EOF
module.exports = {
  apps: [{
    name: 'app-server',
    script: './test-server.js',
    instances: 1,
    autorestart: true,
    watch: false,
    max_memory_restart: '1G',
    env: {
      NODE_ENV: 'production',
      PORT: ${PORT}
    }
  }]
};
EOF

# Start the test server with PM2
echo -e "${YELLOW}Starting test server with PM2...${NC}"
cd ~/apps
pm2 start ecosystem.config.js
pm2 save
pm2 startup systemd -u $USER --hp /home/$USER

# Start Apache (without SSL for now)
echo -e "${YELLOW}Starting Apache...${NC}"
sudo systemctl start httpd

# Setup SSL with Let's Encrypt
echo -e "${YELLOW}Setting up SSL with Let's Encrypt...${NC}"
echo -e "${YELLOW}NOTE: Make sure your domain DNS is pointing to this server before running certbot${NC}"
echo -e "${YELLOW}Run this command manually after DNS is configured:${NC}"
echo -e "${GREEN}~/complete-ssl-setup.sh ${DOMAIN} ${PORT}${NC}"

# Create setup completion script
cat > ~/complete-ssl-setup.sh << 'EOF'
#!/bin/bash
# Run this after DNS is configured: ./complete-ssl-setup.sh domain.com port
set -e

if [ \$# -lt 2 ]; then
    echo "Usage: ./complete-ssl-setup.sh domain.com port"
    exit 1
fi

DOMAIN=\$1
PORT=\$2
EMAIL="${CERTBOT_EMAIL:?Set CERTBOT_EMAIL to your own certificate contact email}"

echo "Step 1: Obtaining SSL certificate for \${DOMAIN}..."
sudo certbot certonly --webroot -w /var/www/html -d \${DOMAIN} --non-interactive --agree-tos --email \${EMAIL}

echo "Step 2: Updating Apache configuration with HTTPS..."
sudo tee /etc/httpd/conf.d/\${DOMAIN}.conf > /dev/null <<APACHECONF
# HTTP - Redirect to HTTPS
<VirtualHost *:80>
    ServerName \${DOMAIN}

    # Allow Let's Encrypt verification
    <Directory /var/www/html/.well-known>
        Require all granted
    </Directory>

    # Redirect everything else to HTTPS
    RewriteEngine On
    RewriteCond %{REQUEST_URI} !^/\.well-known
    RewriteCond %{HTTPS} off
    RewriteRule ^(.*)$ https://%{HTTP_HOST}\$1 [R=301,L]
</VirtualHost>

# HTTPS
<VirtualHost *:443>
    ServerName \${DOMAIN}

    # SSL Configuration
    SSLEngine on
    SSLCertificateFile /etc/letsencrypt/live/\${DOMAIN}/fullchain.pem
    SSLCertificateKeyFile /etc/letsencrypt/live/\${DOMAIN}/privkey.pem

    # Security Headers
    Header always set Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"
    Header always set X-Frame-Options "DENY"
    Header always set X-Content-Type-Options "nosniff"
    Header always set Referrer-Policy "strict-origin-when-cross-origin"

    # Proxy Configuration
    ProxyRequests Off
    ProxyPreserveHost On
    ProxyPass / http://localhost:\${PORT}/
    ProxyPassReverse / http://localhost:\${PORT}/

    # WebSocket support
    RewriteEngine On
    RewriteCond %{HTTP:Upgrade} =websocket [NC]
    RewriteRule /(.*) ws://localhost:\${PORT}/\\\$1 [P,L]

    # Proxy timeouts
    ProxyTimeout 600

    # Logging
    ErrorLog /var/log/httpd/\${DOMAIN}-error.log
    CustomLog /var/log/httpd/\${DOMAIN}-access.log combined
</VirtualHost>
APACHECONF

echo "Step 3: Testing Apache configuration..."
sudo httpd -t

echo "Step 4: Restarting Apache..."
sudo systemctl restart httpd

echo ""
echo "SSL setup complete!"
echo "Your site should now be accessible at https://\${DOMAIN}"
EOF
chmod +x ~/complete-ssl-setup.sh

# Setup auto-renewal for SSL
echo -e "${YELLOW}Setting up SSL auto-renewal...${NC}"
echo "0 0,12 * * * /usr/bin/certbot renew --quiet" | sudo crontab -

# Create helpful scripts
echo -e "${YELLOW}Creating helper scripts...${NC}"

# Status check script
cat > ~/check-status.sh << 'EOF'
#!/bin/bash
echo "=== Service Status ==="
echo "Apache: $(systemctl is-active httpd)"
echo "PM2 Apps:"
pm2 list
echo ""
echo "=== Apache Error Log (last 10 lines) ==="
sudo tail -10 /var/log/httpd/error_log
echo ""
echo "=== Port Status ==="
sudo netstat -tlnp | grep -E ":(80|443|${PORT})"
EOF
chmod +x ~/check-status.sh

# Deployment script
cat > ~/deploy-app.sh << 'EOF'
#!/bin/bash
# Usage: ./deploy-app.sh <git-repo-url>
if [ $# -eq 0 ]; then
    echo "Usage: ./deploy-app.sh <git-repo-url>"
    exit 1
fi

cd ~/apps
git clone $1 app
cd app
npm install
pm2 delete app-server
pm2 start web-server.js --name app-server
pm2 save
EOF
chmod +x ~/deploy-app.sh

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Setup Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "1. Make sure your DNS A record points ${DOMAIN} to this server's IP"
echo "2. Run: ${GREEN}~/complete-ssl-setup.sh${NC} to setup SSL"
echo "3. Deploy your app: ${GREEN}~/deploy-app.sh <your-git-repo>${NC}"
echo "4. Check status: ${GREEN}~/check-status.sh${NC}"
echo ""
echo -e "${YELLOW}Test URLs:${NC}"
echo "- http://${DOMAIN} (will redirect to HTTPS after SSL setup)"
echo "- https://${DOMAIN} (after SSL setup)"
echo ""
echo -e "${YELLOW}Important Files:${NC}"
echo "- Apache Config: /etc/httpd/conf.d/${DOMAIN}.conf"
echo "- App Directory: ~/apps/"
echo "- PM2 Commands: pm2 list, pm2 logs, pm2 restart app-server"
echo ""
echo -e "${GREEN}A test server is running on port ${PORT}${NC}"
