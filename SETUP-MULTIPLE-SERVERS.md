⏺ Complete Steps to Add a New Server on Same EC2 (Different Port)

  1. Create DNS A Record in Route 53 FIRST

  - Name: yourapp
  - Type: A
  - Value: Your EC2 IP
  - TTL: 300
  - Wait 2-5 minutes for DNS propagation

  2. Create TEMPORARY HTTP-only Config for SSL Certificate

  sudo nano /etc/httpd/conf.d/yourapp.conf

  Add this simple config:
  <VirtualHost *:80>
      ServerName yourapp.yourdomain.com
      DocumentRoot /var/www/html

      # Allow Let's Encrypt verification
      <Directory /var/www/html/.well-known>
          Require all granted
      </Directory>

      # Proxy everything except .well-known
      <LocationMatch "^/(?!\.well-known)">
          ProxyPass http://localhost:YOUR_PORT/
          ProxyPassReverse http://localhost:YOUR_PORT/
      </LocationMatch>
  </VirtualHost>

  3. Reload Apache & Get SSL Certificate

  sudo systemctl reload httpd
  sudo certbot certonly --webroot -w /var/www/html -d yourapp.yourdomain.com

  4. UPDATE to Full HTTPS Config

  Replace the config with:
  # HTTP - Redirect to HTTPS
  <VirtualHost *:80>
      ServerName yourapp.yourdomain.com
      Redirect permanent / https://yourapp.yourdomain.com/
  </VirtualHost>

  # HTTPS
  <VirtualHost *:443>
      ServerName yourapp.yourdomain.com

      SSLEngine on
      SSLCertificateFile /etc/letsencrypt/live/yourapp.yourdomain.com/fullchain.pem car wash
      SSLCertificateKeyFile
  /etc/letsencrypt/live/yourapp.yourdomain.com/privkey.pem

      ProxyPreserveHost On
      ProxyRequests Off
      ProxyPass / http://localhost:YOUR_PORT/
      ProxyPassReverse / http://localhost:YOUR_PORT/

      ErrorLog /var/log/httpd/yourapp-error.log
      CustomLog /var/log/httpd/yourapp-access.log combined
  </VirtualHost>

  5. Final Reload

  sudo httpd -t
  sudo systemctl reload httpd

  6. Start Your App

  pm2 start app.js --name yourapp

  Key point: The temporary HTTP config is crucial because Let's Encrypt needs to
  verify domain ownership via HTTP before issuing the SSL certificate!
