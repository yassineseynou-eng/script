#!/usr/bin/env bash

set -e

##
# Global variables
##

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'
BOLD=$(tput bold 2>/dev/null || echo '')
NORM=$(tput sgr0 2>/dev/null || echo '')
DEBIAN_VER='Debian GNU/Linux 12'
BOOT_SPACE='51200'
SYSTEM_SPACE='358400'
OLD_NIC_NAMING=true
ZEN_VER='8.1'
ZENTYAL_REPOSITORY_NAME='zentyal.sources'
BASE_REPO_KEY_DIR='/etc/apt/trusted.gpg.d'
ZEN_REPO_KEY="https://keys.zentyal.org/zentyal-${ZEN_VER}-packages-org.asc"
ZEN_REPO_URL="deb [signed-by=${BASE_REPO_KEY_DIR}/zentyal-${ZEN_VER}-packages-org.asc] https://packages.zentyal.org/zentyal ${ZEN_VER} main extra"


##
# Functions
##

# CHANGEMENT : check_ubuntu → check_debian
# lsb_release retourne "Debian GNU/Linux 12" sur Debian 12 (bookworm)
function check_debian
{
  echo -e "\n${GREEN} - Vérification de la version Debian...${NC}"

  if ! lsb_release -d | grep -qE "Debian GNU/Linux 12"
    then
      echo -e "${RED}  La version utilisée n'est pas valide. Ce script requiert Debian 12 (Bookworm).${NC}"
      exit 1
  fi

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function check_broken_packages
{
  echo -e "${GREEN} - Vérification des paquets cassés...${NC}"

  if [[ $(dpkg -l | grep -Ev '^ii|rc' | awk '{if(NR>5)print}' | wc -l) -gt 0 ]]
    then
      echo -e "${RED}  Des paquets cassés ont été détectés, tentative de réparation...${NC}"

      for i in {1..10}; do DEBIAN_FRONTEND=noninteractive dpkg --configure -a; done

      if [[ $(dpkg -l | grep -Ev '^ii|rc' | awk '{if(NR>5)print}' | wc -l) -gt 0 ]]
        then
          echo -e "${RED}  Impossible de réparer les paquets cassés.${NC}"
          exit 1
      fi

      echo -e "${GREEN} Paquets cassés réparés. ${NORM}";echo
  fi

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function check_available_packages
{
  echo -e "${GREEN} - Vérification des mises à jour disponibles...${NC}"

  apt -qq update
  if [[ $(apt list --upgradable 2> /dev/null | wc -l) -gt 1 ]]
    then
      echo -e "${RED}  Le serveur n'est pas à jour. Veuillez exécuter : sudo apt dist-upgrade${NC}"
      exit 1
  fi

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function check_disk_space
{
  echo -e "${GREEN} - Vérification de l'espace disque disponible...${NC}"

  if [ $(df /boot | tail -1 | awk '{print $4}') -lt ${BOOT_SPACE} ];
    then
      echo -e "${RED}  Espace insuffisant sur /boot (moins de 50MB disponibles)${NC}"
      exit 1
  fi

  for partition in / /var
    do
      if [ $(df ${partition} | tail -1 | awk '{print $4}') -lt ${SYSTEM_SPACE} ];
        then
          echo -e "${RED}  Espace insuffisant sur la partition '${partition}' (moins de 350MB disponibles)${NC}"
          exit 1
      fi
    done

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function check_connection
{
  local CHECK_DOMAIN='google.com'

  echo -e "${GREEN} - Vérification de la connexion Internet...${NC}"

  # CHANGEMENT : Installation de iputils-ping si absent (courant sur Debian minimal)
  if [[ ! -f '/usr/bin/ping' ]]
    then
      echo -e "${YELLOW}  La commande ping est absente, installation en cours...${NC}"
      DEBIAN_FRONTEND=noninteractive apt-get install -y iputils-ping
  fi

  if ! ping -4 -W 15 -q -c 5 ${CHECK_DOMAIN} > /dev/null
    then
      echo -e "${RED}  Problème de résolution Internet.${NC}"
      exit 1
  fi

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function check_webadmin_port
{
  echo -e "${GREEN} - Vérification du port Webadmin 8443/tcp...${NC}"

  if ss -tunpl | grep -q '8443'
    then
      echo -e "${RED}  Le port 8443/tcp est déjà utilisé.${NC}"
      exit 1
  fi

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function check_nic_names
{
  echo -e "${GREEN} - Vérification du nommage des interfaces réseau...${NC}\n"

  interface_names=$(ip -o link show | awk -F': ' '{print $2}' | grep -E 'enp' || true)

  if [ -z "${interface_names}" ] && [ "${OLD_NIC_NAMING}" == true ]; then
    echo -e "${RED}  Le nommage des interfaces réseau n'utilise pas 'eth'. Vous pouvez ignorer cela en passant la variable 'OLD_NIC_NAMING' à false, ou exécuter les commandes suivantes :${NC}"
cat <<EOF
    sed -i 's/\(GRUB_CMDLINE_LINUX_DEFAULT=".*\)"/\1 net.ifnames=0 biosdevname=0"/' /etc/default/grub
    update-grub
    reboot
EOF
    exit 1
  fi

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function check_requirements
{
  # CHANGEMENT : check_ubuntu → check_debian
  check_debian
  check_broken_packages
  check_disk_space
  check_available_packages
  check_connection
  check_webadmin_port
  check_nic_names
}


function set_repository_zentyal() {
  echo -e "\n${YELLOW} Exécution de set_repository_zentyal...${NC}"

  if [[ ! -f ${BASE_REPO_KEY_DIR}/zentyal-${ZEN_VER}-packages-org.asc ]]; then
    rm -f ${BASE_REPO_KEY_DIR}/zentyal-*-packages-org.asc
  fi

  wget -qO- ${ZEN_REPO_KEY} -O ${BASE_REPO_KEY_DIR}/zentyal-${ZEN_VER}-packages-org.asc

cat > /etc/apt/sources.list.d/${ZENTYAL_REPOSITORY_NAME} <<EOF
# Dépôt Zentyal
Types: deb
URIs: https://packages.zentyal.org/zentyal
Suites: ${ZEN_VER}
Components: main extra
Signed-By: ${BASE_REPO_KEY_DIR}/zentyal-${ZEN_VER}-packages-org.asc

EOF

  echo -e "${GREEN}...OK${NC}";echo
}


function set_repository_firefox() {
  # CHANGEMENT : Mozilla n'a pas de dépôt .deb officiel pour Debian.
  # On installe Firefox-ESR depuis les dépôts Debian officiels (stable sur Debian 12).
  # Si tu as besoin de la dernière version stable de Firefox, utilise le binaire tar.gz de Mozilla.

  echo -e "\n${YELLOW} Exécution de set_repository_firefox (Debian : utilisation de Firefox-ESR)...${NC}"

  # Activation du dépôt non-free si nécessaire (pour certains codecs liés au bureau)
  # Firefox-ESR est dans le dépôt 'main' de Debian 12, aucun dépôt externe requis
  echo -e "${GREEN} Firefox-ESR sera installé depuis les dépôts Debian officiels.${NC}"

  echo -e "${GREEN}...OK${NC}";echo
}


function set_repository_docker() {
  # CHANGEMENT : URL Docker adaptée pour Debian (ubuntu → debian, noble → bookworm)
  # CORRECTION : utilisation de /etc/apt/keyrings/ (standard Debian 12 moderne)
  #              et nettoyage des anciennes entrées Docker pour éviter les conflits Signed-By

  echo -e "\n${YELLOW} Exécution de set_repository_docker...${NC}"

  DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates gnupg

  # Dossier standard pour les clés APT sur Debian 12
  DOCKER_KEY_DIR='/etc/apt/keyrings'
  mkdir -p ${DOCKER_KEY_DIR}

  # Suppression de toute ancienne clé Docker (peu importe l'emplacement)
  rm -f ${DOCKER_KEY_DIR}/docker.gpg
  rm -f ${BASE_REPO_KEY_DIR}/docker.gpg

  # Suppression de toute ancienne entrée Docker dans les sources APT pour éviter les conflits
  for repo in $(find /etc/apt/sources.list.d/ -type f); do
    sed -i '/download.docker.com/d' ${repo}
  done
  sed -i '/download.docker.com/d' /etc/apt/sources.list

  # Téléchargement de la clé GPG Docker en deux étapes pour éviter le conflit de pipe
  wget -q https://download.docker.com/linux/debian/gpg -O /tmp/docker.gpg.tmp
  gpg --dearmor < /tmp/docker.gpg.tmp > ${DOCKER_KEY_DIR}/docker.gpg
  rm -f /tmp/docker.gpg.tmp
  chmod a+r ${DOCKER_KEY_DIR}/docker.gpg

cat >> /etc/apt/sources.list.d/${ZENTYAL_REPOSITORY_NAME} <<EOF
# Dépôt Docker
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: bookworm
Components: stable
Signed-By: /etc/apt/keyrings/docker.gpg

EOF

  echo -e "${GREEN}...OK${NC}";echo
}


function add_repositories
{
  echo -e "${GREEN} - Ajout des dépôts requis...${NC}\n"

  for url in packages.zentyal.com packages.zentyal.org archive.zentyal.org archive.zentyal.com
    do
      sed -i "/${url}/d" /etc/apt/sources.list

      for repo in $(find /etc/apt/sources.list.d/ -type f)
        do
          sed -i "/${url}/d" ${repo}
        done
    done

  set_repository_zentyal
  set_repository_firefox
  set_repository_docker
}


function zentyal_gui
{
  echo -e "${GREEN} - Installation de l'environnement graphique...${NC}\n"

  echo 'lxdm shared/default-x-display-manager select lxdm' | debconf-set-selections
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ${ZEN_GUI}

  if [[ ! -f /etc/X11/default-display-manager ]]
    then
      echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
      return 0
  fi

  CUR_GUI=$(cat /etc/X11/default-display-manager | xargs basename)

  # CHANGEMENT : Ajout du cas gdm (Debian desktop par défaut) en plus de gdm3
  case ${CUR_GUI} in
    gdm3|gdm) ## Debian/GNOME
      echo 'gdm3 shared/default-x-display-manager select lxdm' | debconf-set-selections
      DEBIAN_FRONTEND=noninteractive dpkg-reconfigure --force gdm3 2>/dev/null || true
      systemctl disable gdm3 lxdm 2>/dev/null || true
      which lxdm > /etc/X11/default-display-manager
    ;;
    sddm) ## KDE
      echo 'sddm shared/default-x-display-manager select lxdm' | debconf-set-selections
      DEBIAN_FRONTEND=noninteractive dpkg-reconfigure --force sddm
      systemctl disable sddm lxdm
      which lxdm > /etc/X11/default-display-manager
    ;;
    lightdm) ## XFCE / LXDE
      echo 'lightdm shared/default-x-display-manager select lxdm' | debconf-set-selections
      DEBIAN_FRONTEND=noninteractive dpkg-reconfigure --force lightdm
      systemctl disable lightdm lxdm
      which lxdm > /etc/X11/default-display-manager
    ;;
  esac

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo

  echo -e "${GREEN} - Configuration de l'environnement graphique...${NC}\n"

  systemctl stop lxdm
  /usr/share/zenbuntu-desktop/x11-setup >> /var/tmp/zentyal-installer.log 2>&1
  systemctl enable --now zentyal.lxdm

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function fix_debian_dependencies
{
  echo -e "${GREEN} - Correction des dépendances Debian...${NC}\n"

  # plymouth-theme-ubuntu-text → plymouth-themes (équivalent Debian)
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends plymouth-themes

  # Créer un faux paquet plymouth-theme-ubuntu-text pour satisfaire la dépendance de zenbuntu-core
  DEBIAN_FRONTEND=noninteractive apt-get install -y equivs

  cat > /tmp/plymouth-theme-ubuntu-text.control <<EOF
Section: misc
Priority: optional
Standards-Version: 3.9.2
Package: plymouth-theme-ubuntu-text
Version: 99.0
Description: Fake plymouth-theme-ubuntu-text for Zentyal on Debian
EOF
  cd /tmp && equivs-build plymouth-theme-ubuntu-text.control
  dpkg -i /tmp/plymouth-theme-ubuntu-text_99.0_all.deb || true
  cd -

  # ntp → chrony (recommandé sur Debian 12, systemd-timesyncd déjà présent)
  # On crée aussi un faux paquet ntp pour satisfaire zenbuntu-core
  cat > /tmp/ntp.control <<EOF
Section: misc
Priority: optional
Standards-Version: 3.9.2
Package: ntp
Version: 99.0
Description: Fake ntp for Zentyal on Debian (replaced by chrony)
EOF
  cd /tmp && equivs-build ntp.control
  dpkg -i /tmp/ntp_99.0_all.deb || true
  cd -

  # mysql-server → default-mysql-server (MariaDB sur Debian 12)
  DEBIAN_FRONTEND=noninteractive apt-get install -y default-mysql-server

  # Créer un faux paquet mysql-server pour satisfaire zentyal-core
  cat > /tmp/mysql-server.control <<EOF
Section: misc
Priority: optional
Standards-Version: 3.9.2
Package: mysql-server
Version: 99.0
Depends: default-mysql-server
Description: Fake mysql-server for Zentyal on Debian (replaced by MariaDB)
EOF
  cd /tmp && equivs-build mysql-server.control
  dpkg -i /tmp/mysql-server_99.0_all.deb || true
  cd -

  # update-notifier-common → paquet Ubuntu uniquement, on crée un faux paquet
  cat > /tmp/update-notifier-common.control <<EOF
Section: misc
Priority: optional
Standards-Version: 3.9.2
Package: update-notifier-common
Version: 99.0
Description: Fake update-notifier-common for Zentyal on Debian
EOF
  cd /tmp && equivs-build update-notifier-common.control
  dpkg -i /tmp/update-notifier-common_99.0_all.deb || true
  cd -

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo
}


function zentyal_installation
{
  echo -e "${GREEN} - Installation de Zentyal...${NC}\n"

  apt update
  fix_debian_dependencies
  DEBIAN_FRONTEND=noninteractive apt install -y --no-install-recommends zentyal zenbuntu-core

  touch /var/lib/zentyal/.commercial-edition
  touch /var/lib/zentyal/.license

  echo -e "${GREEN}${BOLD}...OK${NC}${NORM}";echo

  echo -e "\n${GREEN}${BOLD}Installation terminée. Accédez à l'interface Web Zentyal via :

    * https://<adresse-ip-zentyal>:8443/

  ${NC}${NORM}"

  if [[ -n ${ZEN_GUI} ]]
    then
      zentyal_gui
  fi
}


##
# Vérification des droits root
##

if [[ ${EUID} -ne 0 ]]
  then
    echo -e "${RED}  Ce script doit être exécuté avec les droits 'sudo'.${NC}"
    exit 1
fi

echo -n "Voulez-vous installer l'environnement graphique Zentyal ? (n|y) "
read ZEN_GUI

if [[ ${ZEN_GUI^} == 'Y' ]]
  then
    ZEN_GUI='zenbuntu-desktop'
elif [[ ${ZEN_GUI^} == 'N' ]]
  then
    ZEN_GUI=''
  else
    echo "Réponse invalide. Veuillez saisir 'y' ou 'n'."
    exit 1
fi


##
# Exécution des fonctions
##

check_requirements
add_repositories
zentyal_installation


###
# Commandes finales
###

# CHANGEMENT : cloud-init n'est pas installé par défaut sur Debian 12.
# On désactive uniquement s'il est présent.
if dpkg -l cloud-init &>/dev/null; then
  touch /etc/cloud/cloud-init.disabled
  echo -e "${GREEN} cloud-init désactivé.${NC}"
fi
