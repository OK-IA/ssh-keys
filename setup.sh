#!/bin/bash

# Setup SSH - OK IA
# Configura acesso SSH seguro com chaves da equipe
# Uso: curl -fsSL https://raw.githubusercontent.com/OK-IA/ssh-keys/main/setup.sh | bash
# Autor: OK IA
# Data: 2026-03-18

set -e

KEYS_URL="https://raw.githubusercontent.com/OK-IA/ssh-keys/main/authorized_keys"
SSH_PORT="22222"
ADMIN_USER="administrator"
SSHD_CONFIG="/etc/ssh/sshd_config"

log() { echo "[$(date '+%H:%M:%S')] $1"; }

echo "=========================================="
echo "  OK IA - SETUP SSH SEGURO"
echo "=========================================="
echo ""

# --- Verificacao de root ---

if [ "$(id -u)" -ne 0 ]; then
    echo "ERRO: Execute como root"
    echo "  sudo bash -c \"\$(curl -fsSL $KEYS_URL)\""
    exit 1
fi

# --- Detectar ferramenta de download ---

if command -v curl &>/dev/null; then
    DOWNLOAD="curl -fsSL"
elif command -v wget &>/dev/null; then
    DOWNLOAD="wget -qO-"
else
    echo "ERRO: curl ou wget necessario"
    exit 1
fi

# --- Criar usuario administrator ---

echo "Configurando usuario $ADMIN_USER..."
if id "$ADMIN_USER" &>/dev/null; then
    log "Usuario $ADMIN_USER ja existe"
else
    echo ""
    echo "Defina a senha para o usuario $ADMIN_USER (fallback de emergencia):"
    read -s -p "  Senha: " ADMIN_PASS < /dev/tty
    echo ""
    read -s -p "  Confirme: " ADMIN_PASS_CONFIRM < /dev/tty
    echo ""
    echo ""

    if [ "$ADMIN_PASS" != "$ADMIN_PASS_CONFIRM" ]; then
        echo "ERRO: As senhas nao coincidem"
        exit 1
    fi

    if [ ${#ADMIN_PASS} -lt 8 ]; then
        echo "ERRO: Senha deve ter no minimo 8 caracteres"
        exit 1
    fi

    useradd -m -s /bin/bash -G sudo "$ADMIN_USER"
    echo "${ADMIN_USER}:${ADMIN_PASS}" | chpasswd
    log "Usuario $ADMIN_USER criado com sudo"
fi
echo ""

# --- Baixar chaves da equipe ---

echo "Baixando chaves SSH da equipe..."
TEAM_KEYS=$($DOWNLOAD "$KEYS_URL" 2>/dev/null) || true

VALID_KEYS=$(echo "$TEAM_KEYS" | grep -v '^#' | grep -v '^$' | grep '^ssh-' || true)
KEY_COUNT=$(echo "$VALID_KEYS" | grep -c '^ssh-' || true)

if [ "$KEY_COUNT" -eq 0 ]; then
    echo "ERRO: Nenhuma chave SSH encontrada em $KEYS_URL"
    echo "Verifique se o repositorio OK-IA/ssh-keys esta acessivel"
    exit 1
fi

log "$KEY_COUNT chave(s) SSH encontrada(s)"
echo ""

# --- Instalar chaves no root ---

install_keys() {
    local target_user="$1"
    local home_dir="$2"
    local ssh_dir="${home_dir}/.ssh"
    local ak_file="${ssh_dir}/authorized_keys"
    local added=0

    mkdir -p "$ssh_dir"
    chmod 700 "$ssh_dir"
    touch "$ak_file"
    chmod 600 "$ak_file"

    while IFS= read -r key; do
        [ -z "$key" ] && continue
        if ! grep -qF "$key" "$ak_file" 2>/dev/null; then
            echo "$key" >> "$ak_file"
            added=$((added + 1))
        fi
    done <<< "$VALID_KEYS"

    chown -R "${target_user}:${target_user}" "$ssh_dir"

    log "$target_user: $added nova(s), $(grep -c '^ssh-' "$ak_file" || echo 0) total"
}

echo "Instalando chaves SSH..."
install_keys "root" "/root"
install_keys "$ADMIN_USER" "/home/${ADMIN_USER}"
echo ""

# --- Configurar SSHD ---

echo "Configurando SSH..."
BACKUP_FILE="${SSHD_CONFIG}.bak.$(date +%Y%m%d_%H%M%S)"
cp "$SSHD_CONFIG" "$BACKUP_FILE"
log "Backup: $BACKUP_FILE"

set_param() {
    local param="$1"
    local value="$2"
    if grep -qE "^#?${param}\s" "$SSHD_CONFIG"; then
        sed -i "s/^#*${param}.*/${param} ${value}/" "$SSHD_CONFIG"
    else
        echo "${param} ${value}" >> "$SSHD_CONFIG"
    fi
}

set_param "Port" "$SSH_PORT"
set_param "PermitRootLogin" "prohibit-password"
set_param "PubkeyAuthentication" "yes"
set_param "PasswordAuthentication" "no"
set_param "ChallengeResponseAuthentication" "no"
set_param "MaxAuthTries" "3"
set_param "LoginGraceTime" "30"
set_param "ClientAliveInterval" "300"
set_param "ClientAliveCountMax" "2"
set_param "X11Forwarding" "no"
set_param "PrintMotd" "no"
set_param "UsePAM" "yes"

MATCH_BLOCK="Match User ${ADMIN_USER}"
if ! grep -qF "$MATCH_BLOCK" "$SSHD_CONFIG"; then
    echo "" >> "$SSHD_CONFIG"
    echo "# Permitir senha apenas para $ADMIN_USER (fallback de emergencia)" >> "$SSHD_CONFIG"
    echo "$MATCH_BLOCK" >> "$SSHD_CONFIG"
    echo "    PasswordAuthentication yes" >> "$SSHD_CONFIG"
fi

# --- Validar e reiniciar ---

log "Validando configuracao..."
if ! sshd -t 2>/dev/null; then
    echo "ERRO: Configuracao invalida. Restaurando backup..."
    cp "$BACKUP_FILE" "$SSHD_CONFIG"
    echo "Backup restaurado. SSH nao foi alterado."
    exit 1
fi

log "Reiniciando SSH..."
systemctl restart sshd

echo ""
echo "=========================================="
echo "  SETUP CONCLUIDO"
echo "=========================================="
echo ""

SERVER_IP=$(hostname -I 2>/dev/null | awk '{print $1}' || echo "IP_DO_SERVIDOR")

echo "Configuracao aplicada:"
echo "  Porta:         $SSH_PORT"
echo "  Root:          somente chave SSH"
echo "  Senha:         desabilitada (exceto $ADMIN_USER)"
echo "  Chaves:        $KEY_COUNT da equipe OK IA"
echo "  Hardening:     MaxAuthTries=3, LoginGraceTime=30s"
echo ""
echo "Acesso dia a dia (chave SSH):"
echo "  ssh -p $SSH_PORT root@$SERVER_IP"
echo ""
echo "Acesso emergencia (senha):"
echo "  ssh -p $SSH_PORT ${ADMIN_USER}@$SERVER_IP"
echo "  sudo su -"
echo ""
echo "IMPORTANTE: Teste em outro terminal ANTES de fechar esta sessao!"
echo "  ssh -p $SSH_PORT root@$SERVER_IP"
echo ""
echo "Para reverter:"
echo "  cp $BACKUP_FILE $SSHD_CONFIG && systemctl restart sshd"
