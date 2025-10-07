#!/bin/sh

set -e

print_banner() {
    echo "=================================================="
    echo "    Tailscale Subnet Router Setup Wizard"
    echo "=================================================="
    echo ""
}

print_step() {
    echo "[$1] $2"
    echo ""
}

validate_auth_key() {
    if [ -z "$1" ]; then
        return 1
    fi
    case "$1" in
        tskey-auth-*|tskey-reusable-*)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

get_auth_key() {
    while true; do
        echo "Enter your Tailscale auth key:"
        echo "(Should start with 'tskey-auth-' or 'tskey-reusable-')"
        printf "> "
        read -r auth_key

        if validate_auth_key "$auth_key"; then
            TAILSCALE_AUTH_KEY="$auth_key"
            break
        else
            echo "❌ Invalid auth key format. Please try again."
            echo ""
        fi
    done
    echo "✅ Auth key validated"
    echo ""
}

get_hostname() {
    echo "Enter hostname for this device (or press Enter for default 'tailscale-router'):"
    printf "> "
    read -r hostname

    if [ -z "$hostname" ]; then
        TAILSCALE_HOSTNAME="tailscale-router"
    else
        TAILSCALE_HOSTNAME="$hostname"
    fi
    echo "✅ Hostname set to: $TAILSCALE_HOSTNAME"
    echo ""
}

get_routes() {
    echo "Configure subnet routes to advertise:"
    echo "1) Default routes (192.168.0.0/16, 10.0.0.0/8, 172.16.0.0/12)"
    echo "2) Custom routes"
    echo "3) No routes"
    printf "Choose option [1-3]: "
    read -r route_choice

    case "$route_choice" in
        1)
            TAILSCALE_ROUTES="192.168.0.0/16,10.0.0.0/8,172.16.0.0/12"
            ;;
        2)
            echo "Enter custom routes (comma-separated, e.g., 192.168.1.0/24,10.1.0.0/16):"
            printf "> "
            read -r custom_routes
            TAILSCALE_ROUTES="$custom_routes"
            ;;
        3)
            TAILSCALE_ROUTES=""
            ;;
        *)
            echo "Invalid choice, using default routes"
            TAILSCALE_ROUTES="192.168.0.0/16,10.0.0.0/8,172.16.0.0/12"
            ;;
    esac
    echo "✅ Routes configured: $TAILSCALE_ROUTES"
    echo ""
}

get_exit_node() {
    echo "Enable exit node functionality?"
    echo "This allows other devices to route ALL internet traffic through this node."
    echo "1) Yes - Enable exit node"
    echo "2) No - Subnet router only"
    printf "Choose option [1-2]: "
    read -r exit_choice

    case "$exit_choice" in
        1)
            TAILSCALE_EXIT_NODE="true"
            echo "✅ Exit node enabled"
            ;;
        *)
            TAILSCALE_EXIT_NODE="false"
            echo "✅ Exit node disabled"
            ;;
    esac
    echo ""
}

confirm_settings() {
    echo "=================================================="
    echo "Configuration Summary:"
    echo "=================================================="
    echo "Auth Key: ${TAILSCALE_AUTH_KEY:0:15}..."
    echo "Hostname: $TAILSCALE_HOSTNAME"
    echo "Routes: $TAILSCALE_ROUTES"
    echo "Exit Node: $TAILSCALE_EXIT_NODE"
    echo ""
    echo "Do you want to proceed with installation? [y/N]"
    printf "> "
    read -r confirm

    case "$confirm" in
        y|Y|yes|YES)
            return 0
            ;;
        *)
            echo "Installation cancelled"
            exit 0
            ;;
    esac
}

install_files() {
    print_step "1/4" "Installing Tailscale setup script..."
    cp tailscale-setup.sh /usr/local/bin/tailscale-setup.sh
    chmod +x /usr/local/bin/tailscale-setup.sh

    print_step "2/4" "Installing OpenRC service..."
    cp tailscale-router /etc/init.d/tailscale-router
    chmod +x /etc/init.d/tailscale-router

    print_step "3/4" "Creating configuration file..."
    cat > /etc/conf.d/tailscale-router << EOF
TAILSCALE_AUTH_KEY="$TAILSCALE_AUTH_KEY"
TAILSCALE_HOSTNAME="$TAILSCALE_HOSTNAME"
TAILSCALE_ROUTES="$TAILSCALE_ROUTES"
TAILSCALE_EXIT_NODE="$TAILSCALE_EXIT_NODE"
EOF

    print_step "4/4" "Enabling service for startup..."
    rc-update add tailscale-router default
}

start_service() {
    echo "Would you like to start the Tailscale service now? [Y/n]"
    printf "> "
    read -r start_now

    case "$start_now" in
        n|N|no|NO)
            echo "Service not started. You can start it later with:"
            echo "  rc-service tailscale-router start"
            ;;
        *)
            echo "Starting Tailscale service..."
            rc-service tailscale-router start
            echo "✅ Service started successfully!"
            ;;
    esac
}

update_auth_key() {
    print_banner
    echo "🔑 Update Tailscale Auth Key"
    echo ""

    if [ ! -f /etc/conf.d/tailscale-router ]; then
        echo "❌ Tailscale router not installed. Run install first."
        exit 1
    fi

    echo "Current configuration:"
    grep -E "^TAILSCALE_" /etc/conf.d/tailscale-router | sed 's/TAILSCALE_AUTH_KEY="[^"]*"/TAILSCALE_AUTH_KEY="***HIDDEN***"/'
    echo ""

    get_auth_key

    # Update the config file
    sed -i "s/^TAILSCALE_AUTH_KEY=.*/TAILSCALE_AUTH_KEY=\"$TAILSCALE_AUTH_KEY\"/" /etc/conf.d/tailscale-router

    echo "✅ Auth key updated successfully!"
    echo ""

    echo "Restart the service to apply changes? [Y/n]"
    printf "> "
    read -r restart_service

    case "$restart_service" in
        n|N|no|NO)
            echo "Service not restarted. Restart manually with:"
            echo "  rc-service tailscale-router restart"
            ;;
        *)
            echo "Restarting Tailscale service..."
            rc-service tailscale-router restart
            echo "✅ Service restarted successfully!"
            ;;
    esac
}

main() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "❌ This script must be run as root"
        exit 1
    fi

    # Check for update flag
    if [ "$1" = "--update-key" ] || [ "$1" = "-u" ]; then
        update_auth_key
        exit 0
    fi

    # Check if already installed
    if [ -f /etc/conf.d/tailscale-router ]; then
        echo "⚠️  Tailscale router is already installed."
        echo ""
        echo "Choose an option:"
        echo "1) Reinstall (will overwrite configuration)"
        echo "2) Update auth key only"
        echo "3) Exit"
        printf "Choose option [1-3]: "
        read -r choice

        case "$choice" in
            1)
                echo "Proceeding with reinstallation..."
                ;;
            2)
                update_auth_key
                exit 0
                ;;
            *)
                echo "Installation cancelled."
                exit 0
                ;;
        esac
    fi

    print_banner

    get_auth_key
    get_hostname
    get_routes
    get_exit_node
    confirm_settings

    echo "=================================================="
    echo "Installing Tailscale Subnet Router..."
    echo "=================================================="

    install_files

    echo ""
    echo "🎉 Installation completed successfully!"
    echo ""

    start_service

    echo ""
    echo "=================================================="
    echo "Service Management Commands:"
    echo "=================================================="
    echo "Start:   rc-service tailscale-router start"
    echo "Stop:    rc-service tailscale-router stop"
    echo "Status:  rc-service tailscale-router status"
    echo "Logs:    tail -f /var/log/tailscale-router.log"
    echo ""
    echo "Configuration file: /etc/conf.d/tailscale-router"
    echo ""
    echo "📋 IMPORTANT: For Proxmox LXC containers:"
    echo "On the Proxmox host, run this command to enable TUN device:"
    echo "echo -e \"lxc.cgroup2.devices.allow: c 10:200 rwm\\nlxc.mount.entry: /dev/net dev/net none bind,create=dir\\nfeatures: nesting=1\" >> /etc/pve/lxc/CONTAINER-ID.conf"
    echo "Then restart the container: pct restart CONTAINER-ID"
    echo ""
    echo "💡 To update auth key later, run: ./install.sh --update-key"
    echo "=================================================="
}

main "$@"