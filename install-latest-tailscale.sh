#!/bin/sh

# Install latest Tailscale on Alpine Linux
# This script downloads and installs the latest version from GitHub releases

set -e

echo "Installing latest Tailscale on Alpine Linux..."

# Get latest release info
echo "Fetching latest release information..."
LATEST=$(wget -qO- https://api.github.com/repos/tailscale/tailscale/releases/latest)
VERSION=$(echo "$LATEST" | grep '"tag_name"' | cut -d'"' -f4)
URL="https://pkgs.tailscale.com/stable/tailscale_${VERSION#v}_amd64.tgz"

echo "Latest version: $VERSION"
echo "Download URL: $URL"

# Download and extract
echo "Downloading and extracting..."
wget -qO- "$URL" | tar xzf - -C /tmp

# Install binaries
echo "Installing binaries..."
sudo cp /tmp/tailscale_*/tailscale /usr/bin/
sudo cp /tmp/tailscale_*/tailscaled /usr/sbin/

# Clean up
rm -rf /tmp/tailscale_*

# Make executable
sudo chmod +x /usr/bin/tailscale /usr/sbin/tailscaled

# Stop old daemon if running
echo "Stopping old tailscale daemon..."
sudo rc-service tailscale stop 2>/dev/null || true
sudo pkill tailscaled 2>/dev/null || true

# Clean up old socket
sudo rm -f /var/run/tailscale/tailscaled.sock

# Create state directory if it doesn't exist
sudo mkdir -p /var/lib/tailscale

# Start new daemon
echo "Starting new tailscale daemon..."
sudo tailscaled --state=/var/lib/tailscale/tailscaled.state &

# Wait a moment for daemon to start
sleep 2

echo "Tailscale $VERSION installed and started successfully!"
echo "Version check:"
tailscale version
echo ""
echo "Run 'tailscale up' to connect to your network"