#!/bin/bash
# Seule commande permise à la clé SSH du monitoring (« command= » dans authorized_keys, voir README.md).
#
# Reçoit la collecte du monitoring sur l'entrée standard et ne l'exécute que si elle est signée par SPYRIT : la clé de
# signature n'est pas sur le monitoring, qui ne peut donc rien faire exécuter d'autre, même piraté.
# Entrée : ligne 1, signature en base64 ; ligne 2, script en base64. Rien n'est écrit sur le disque.
set -u -o pipefail
unset SSH_ORIGINAL_COMMAND BASH_ENV ENV
export PATH=/usr/local/bin:/usr/bin:/bin
umask 077

SIGNERS=$(dirname "$(readlink -f "$0")")/allowed_signers
SIGNATURE='' SCRIPT=''
{ read -r -t 60 SIGNATURE && read -r -t 60 SCRIPT; } < <(head -c 500000)
decode() { printf '%s' "$1" | base64 -d 2>/dev/null; }

if [ -z "$SIGNATURE" ] || [ -z "$SCRIPT" ]; then
  echo "audit refuse : aucun script recu" >&2; exit 3
fi
if ! decode "$SCRIPT" | ssh-keygen -Y verify -f "$SIGNERS" -I audit -n spyrit-security-audit \
    -s <(decode "$SIGNATURE") >/dev/null 2>&1; then
  echo "audit refuse : signature du script invalide" >&2; exit 3
fi

# Priorité basse : l'audit ne doit pas ralentir les sites. Arrêt au bout de 25 minutes.
timeout 1500 nice -n 19 ionice -c 3 /bin/bash --norc --noprofile <(decode "$SCRIPT") < /dev/null
