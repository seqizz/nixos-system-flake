#compdef netman

# Saved VPN connections, the same set `netman vpn` lists.
_netman_vpn_connections() {
  local -a names
  local line
  for line in ${(f)"$(nmcli -t -f TYPE,NAME connection show 2>/dev/null)"}; do
    case $line in
      wireguard:*|vpn:*) names+=("${${line#*:}//\\:/:}") ;;
    esac
  done
  _describe -t connections 'VPN connection' names
}

_netman() {
  local curcontext="$curcontext" state line
  typeset -A opt_args

  _arguments -C \
    '(- *)'{-h,--help}'[show help]' \
    '1: :->command' \
    '*:: :->args'

  case $state in
    command)
      local -a commands=(
        'status:network, DNS and VPN state with every known problem on top'
        'doctor:run the active tests and explain every known failure case found'
        'check:run a NetworkManager connectivity check and print the result'
        'apply:run the DNS policy now on every connected physical link'
        'pause:stop dnscrypt and use DHCP DNS everywhere, for a limited time'
        'resume:end a pause and run the DNS policy'
        'vpn:list VPN connections, or bring one up or down'
      )
      _describe -t commands 'netman command' commands
      ;;
    args)
      case $words[1] in
        status)
          _arguments \
            '(- *)'{-h,--help}'[show help]' \
            '--json[machine readable output]'
          ;;
        pause)
          _arguments \
            '(- *)'{-h,--help}'[show help]' \
            '--sticky[no expiry, stays until netman resume or a reboot]' \
            '1::minutes:'
          ;;
        vpn)
          _arguments \
            '1::action:(up down toggle)' \
            '2::connection:_netman_vpn_connections'
          ;;
      esac
      ;;
  esac
}

_netman "$@"
