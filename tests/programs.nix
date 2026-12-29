# No package of the node holds a server, a client or a tool that the CIS and STIG
# controls want absent (docs/CIS.md), whether or not it is on a PATH.
{
  pkgs,
  system,
  exceptions, # packages that may hold one, with the reason
}:

let
  inherit (pkgs) lib;

  absent = lib.concatLists [
    # Package managers, boot loaders and what changes programs in place.
    [
      "apt"
      "apt-get"
      "dpkg"
      "grub-install"
      "grub-mkconfig"
      "prelink"
      "rpm"
    ]
    # Servers.
    [
      "Xorg"
      "Xwayland"
      "apport"
      "automount"
      "avahi-daemon"
      "cupsd"
      "dhcpd"
      "dnsmasq"
      "dovecot"
      "exim"
    ]
    [
      "gdm"
      "httpd"
      "in.tftpd"
      "kea-dhcp4"
      "named"
      "nginx"
      "nmbd"
      "postfix"
      "rpc.nfsd"
      "rpcbind"
    ]
    [
      "rshd"
      "rsync"
      "sendmail"
      "slapd"
      "smbd"
      "snmpd"
      "squid"
      "talkd"
      "telnetd"
      "vsftpd"
      "xinetd"
      "ypserv"
    ]
    # Clients.
    [
      "ftp"
      "ldapsearch"
      "rcp"
      "rlogin"
      "rsh"
      "talk"
      "telnet"
      "tftp"
      "tnftp"
      "ypbind"
      "ypcat"
    ]
    # Schedulers: systemd's timers are the only one.
    [
      "at"
      "atd"
      "cron"
      "crond"
      "crontab"
    ]
    # Wireless networks.
    [
      "bluetoothd"
      "iwd"
      "wpa_supplicant"
    ]
  ];
in
pkgs.runCommand "programs"
  {
    closure = pkgs.closureInfo { rootPaths = [ system ]; };
    absent = lib.concatLines absent;
    exceptions = lib.attrNames exceptions;
    passAsFile = [ "absent" ];
  }
  ''
    cp $closure/store-paths paths
    for package in $exceptions; do
      name="-$package-[0-9.]*\$"
      grep -q -- "$name" paths || {
        echo "$package is gone: remove its exception"
        exit 1
      }
      grep -v -- "$name" paths > others
      mv others paths
    done

    for path in $(cat paths); do
      for directory in bin sbin libexec; do
        if [ -d $path/$directory ]; then ls $path/$directory; fi
      done
    done | sort -u > programs
    # The list is of the node's programs: an empty one would find nothing.
    grep -qx sshd programs

    if grep -Fx -f $absentPath programs; then
      echo "the node holds these programs, and must not"
      exit 1
    fi
    touch $out
  ''
