#!/bin/bash
# Seule commande permise à la clé SSH du monitoring (« command= » dans ~/.ssh/authorized_keys). Version de référence et
# documentation : tools/security-audit/ du dépôt tma_monitoring.
#
# Reçoit la collecte du monitoring sur l'entrée standard et ne l'exécute que si elle est signée par SPYRIT : la clé de
# signature n'est pas sur le monitoring, qui ne peut donc rien faire exécuter d'autre, même piraté.
# Entrée : ligne 1, signature en base64 ; ligne 2, script en base64. Rien n'est écrit sur le disque.
# Prérequis : OpenSSH 8.1 (« ssh-keygen -Y »).
set -u -o pipefail
unset SSH_ORIGINAL_COMMAND BASH_ENV ENV
export PATH=/usr/local/bin:/usr/bin:/bin
umask 077

SIGNERS=$(dirname "$(readlink -f "$0")")/allowed_signers
SIGNATURE='' SCRIPT=''
{ read -r -t 60 SIGNATURE && read -r -t 60 SCRIPT; } < <(head -c 500000)
decode() { printf '%s' "$1" | base64 -d 2>/dev/null; }
refuse() { echo "audit refuse : $1" >&2; exit 3; }

# Problèmes d'installation, à ne pas confondre avec une falsification.
command -v ssh-keygen >/dev/null || refuse "ssh-keygen est absent du serveur"
[ -r "$SIGNERS" ] || refuse "allowed_signers est absent ou illisible (SPYRIT Essentials mal installe)"
[ -n "$SIGNATURE" ] && [ -n "$SCRIPT" ] || refuse "aucun script recu"

if ! ERROR=$(decode "$SCRIPT" | ssh-keygen -Y verify -f "$SIGNERS" -I audit -n spyrit-security-audit \
    -s <(decode "$SIGNATURE") 2>&1 >/dev/null); then
  case $ERROR in
    *"option -- "*Y*) refuse "OpenSSH 8.1 minimum est necessaire sur le serveur" ;;
    *) refuse "signature du script invalide ($(printf '%s' "$ERROR" | tr -c '[:print:]' ' ' | cut -c1-200))" ;;
  esac
fi

# Priorité basse, si le serveur le permet : l'audit ne doit pas ralentir les sites.
LOW='nice -n 19'
command -v ionice >/dev/null && LOW="$LOW ionice -c 3"
# Arrêt au bout de 25 minutes, forcé 30 secondes plus tard.
timeout -k 30 1500 $LOW /bin/bash --norc --noprofile <(decode "$SCRIPT") < /dev/null
