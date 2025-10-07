#!/bin/sh

set -e

TAILSCALE_AUTH_KEY="${TAILSCALE_AUTH_KEY}"
TAILSCALE_ROUTES="${TAILSCALE_ROUTES:-192.168.0.0/16,10.0.0.0/8,172.16.0.0/12}"
TAILSCALE_HOSTNAME="${TAILSCALE_HOSTNAME:-tailscale-router}"
TAILSCALE_EXIT_NODE="${TAILSCALE_EXIT_NODE:-false}"

if [ -z "$TAILSCALE_AUTH_KEY" ]; then
    echo "ERROR: TAILSCALE_AUTH_KEY environment variable is required"
    exit 1
fi

# Create TUN device if it doesn't exist (for containers)
if [ ! -c /dev/net/tun ]; then
    echo "Creating TUN device..."
    mkdir -p /dev/net
    mknod /dev/net/tun c 10 200
    chmod 600 /dev/net/tun
fi

# Load TUN module if available
modprobe tun 2>/dev/null || echo "Warning: Could not load TUN module (may not be needed)"

echo "Starting Tailscale daemon..."
tailscaled --state=/var/lib/tailscale/tailscaled.state --socket=/var/run/tailscale/tailscaled.sock &

sleep 5

echo "Configuring Tailscale as subnet router..."

# Build tailscale up command
TAILSCALE_CMD="tailscale up --authkey=\"$TAILSCALE_AUTH_KEY\" --hostname=\"$TAILSCALE_HOSTNAME\" --accept-routes --accept-dns=false"

# Add routes if specified
if [ -n "$TAILSCALE_ROUTES" ]; then
    TAILSCALE_CMD="$TAILSCALE_CMD --advertise-routes=\"$TAILSCALE_ROUTES\""
fi

# Add exit node if enabled
if [ "$TAILSCALE_EXIT_NODE" = "true" ]; then
    TAILSCALE_CMD="$TAILSCALE_CMD --advertise-exit-node"
    echo "Exit node functionality enabled"
fi

# Execute the command
eval $TAILSCALE_CMD

echo "Enabling IP forwarding..."
echo 'net.ipv4.ip_forward = 1' >> /etc/sysctl.conf
echo 'net.ipv6.conf.all.forwarding = 1' >> /etc/sysctl.conf
sysctl -p

echo "Tailscale subnet router setup complete"

wait