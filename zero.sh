#!/bin/bash

# Zero Media Devices Script
# WARNING: This script will PERMANENTLY DESTROY ALL DATA on selected devices
# Use with extreme caution!

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print colored output
print_color() {
    local color=$1
    shift
    echo -e "${color}$*${NC}"
}

# Check if running as root
if [[ $EUID -ne 0 ]]; then
   print_color $RED "This script must be run as root (use sudo)"
   exit 1
fi

# Function to list block devices
list_devices() {
    print_color $GREEN "\nAvailable block devices:"
    echo "========================"
    lsblk -d -o NAME,SIZE,TYPE,MOUNTPOINT,MODEL | grep -E "disk|loop" | nl -v 0
}

# Function to get device details
get_device_info() {
    local device=$1
    echo -e "\nDevice Information for $device:"
    echo "================================"
    lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL "$device" 2>/dev/null || echo "Device not found"
    
    # Show if device is mounted
    if mount | grep -q "^$device"; then
        print_color $YELLOW "WARNING: Device is currently mounted!"
    fi
}

# Function to zero a device
zero_device() {
    local device=$1
    local size=$(blockdev --getsize64 "$device" 2>/dev/null || echo "0")
    local size_gb=$(echo "scale=2; $size / 1073741824" | bc)
    
    print_color $RED "\n!!! FINAL WARNING !!!"
    print_color $RED "You are about to PERMANENTLY ERASE ALL DATA on $device (${size_gb}GB)"
    print_color $RED "This action CANNOT be undone!"
    
    echo -n -e "\nType 'YES I WANT TO DESTROY ALL DATA' to proceed: "
    read confirmation
    
    if [[ "$confirmation" != "YES I WANT TO DESTROY ALL DATA" ]]; then
        print_color $GREEN "Operation cancelled."
        return
    fi
    
    # Unmount if mounted
    if mount | grep -q "^$device"; then
        print_color $YELLOW "Unmounting $device..."
        umount "$device"* 2>/dev/null || true
    fi
    
    print_color $YELLOW "\nZeroing $device... This may take a long time."
    print_color $YELLOW "Press Ctrl+C to cancel (data may be partially destroyed)"
    
    # Use dd with progress indicator
    dd if=/dev/zero of="$device" bs=4M status=progress conv=fsync 2>&1 | \
    while IFS= read -r line; do
        echo -ne "\r$line"
    done
    
    echo -e "\n"
    print_color $GREEN "Device $device has been zeroed successfully."
    
    # Optionally create new partition table
    echo -n "Create new GPT partition table on $device? (y/N): "
    read create_gpt
    if [[ "$create_gpt" =~ ^[Yy]$ ]]; then
        sgdisk -Z "$device" >/dev/null 2>&1
        sgdisk -o "$device" >/dev/null 2>&1
        print_color $GREEN "New GPT partition table created."
    fi
}

# Main menu
main_menu() {
    while true; do
        echo -e "\n================================"
        print_color $YELLOW "MEDIA ZEROING UTILITY"
        print_color $RED "WARNING: This tool destroys data!"
        echo "================================"
        echo "1. List all block devices"
        echo "2. Zero a specific device"
        echo "3. Zero all USB devices (DANGEROUS!)"
        echo "4. Exit"
        echo -n "Select option (1-4): "
        read choice
        
        case $choice in
            1)
                list_devices
                ;;
            2)
                list_devices
                echo -n -e "\nEnter device path (e.g., /dev/sdb): "
                read device
                
                if [[ ! -b "$device" ]]; then
                    print_color $RED "Error: $device is not a valid block device"
                    continue
                fi
                
                # Prevent zeroing system drive
                if [[ "$device" == "/dev/sda" ]] || [[ "$device" == "/dev/nvme0n1" ]]; then
                    print_color $RED "WARNING: This appears to be a system drive!"
                    echo -n "Are you ABSOLUTELY SURE you want to proceed? (type 'DESTROY SYSTEM'): "
                    read confirm_system
                    if [[ "$confirm_system" != "DESTROY SYSTEM" ]]; then
                        print_color $GREEN "Operation cancelled."
                        continue
                    fi
                fi
                
                get_device_info "$device"
                zero_device "$device"
                ;;
            3)
                print_color $RED "This will zero ALL USB devices!"
                echo -n "Are you sure? (y/N): "
                read confirm_all
                
                if [[ "$confirm_all" =~ ^[Yy]$ ]]; then
                    usb_devices=$(lsblk -d -o NAME,TRAN | grep usb | awk '{print "/dev/"$1}')
                    if [[ -z "$usb_devices" ]]; then
                        print_color $YELLOW "No USB devices found."
                    else
                        for device in $usb_devices; do
                            get_device_info "$device"
                            zero_device "$device"
                        done
                    fi
                fi
                ;;
            4)
                print_color $GREEN "Exiting..."
                exit 0
                ;;
            *)
                print_color $RED "Invalid option"
                ;;
        esac
    done
}

# Run main menu
main_menu
