# SSH, hardened. Adapted from ~/github/nixlabdots/modules/ssh.nix: key-only,
# single user, no forwarding. Port comes from hosts/bootxnix.nix (45022).
#
# Runs at boot: reachable only from the VPS host and, over the tailnet route to
# 10.77.0.10/32, from tailnet devices the ACLs allow.
{ config, ... }:
{
  services.openssh = {
    enable = true;
    ports = [ config.bootxnix.sshPort ];
    openFirewall = false; # the host firewall + hosts/bootxnix.nix gate the port

    # Persistent daemon rather than socket activation. The socket-activated
    # path (the 26.05 default) leaves sshd.socket reporting "active
    # (listening)" while holding no file descriptors after a rebuild changes
    # the unit - "Unit configuration changed while unit was running ... not
    # functional until restarted" - so the port stops accepting silently. A
    # plain sshd.service is also the thing `systemctl start` acts on cleanly.
    startWhenNeeded = false;

    settings = {
      AllowUsers = [ config.bootxnix.user ];
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      PubkeyAuthentication = true;
      AuthenticationMethods = "publickey";
      X11Forwarding = false;
      AllowAgentForwarding = false;
      AllowTcpForwarding = false;
      PermitTunnel = false;
      AllowStreamLocalForwarding = false;
      MaxAuthTries = 3;
      MaxSessions = 2;
      LoginGraceTime = "30s";
      ClientAliveInterval = 300;
      ClientAliveCountMax = 2;
      UseDns = false;
      PrintMotd = false;
    };
  };
}
