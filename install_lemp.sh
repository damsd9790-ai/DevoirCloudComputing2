#!/bin/bash
# =============================================================
#  SCRIPT D'INSTALLATION AUTOMATIQUE — LEMP STACK
#  Ubuntu Server + Nginx + PHP + MySQL + Formulaire + BDD
#  Usage : sudo bash install_lemp.sh
# =============================================================

set -e  # Arrêt immédiat si une commande échoue

# ─────────────────────────────────────────────
#  COULEURS & HELPERS
# ─────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

info()    { echo -e "${CYAN}[INFO]${NC}  $1"; }
success() { echo -e "${GREEN}[OK]${NC}    $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }
step()    { echo -e "\n${BOLD}${BLUE}━━━ $1 ━━━${NC}"; }

# ─────────────────────────────────────────────
#  VÉRIFICATION ROOT
# ─────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
    error "Ce script doit être exécuté en tant que root : sudo bash $0"
fi

# ─────────────────────────────────────────────
#  CONFIGURATION — MODIFIEZ CES VALEURS
# ─────────────────────────────────────────────
DB_NAME="monsite"
DB_USER="monuser"
DB_PASS="MotDePasse123!"       # ← Changez ce mot de passe
ROOT_PASS="RootSecret456!"     # ← Mot de passe root MySQL
SITE_DIR="/var/www/monsite"
SERVER_NAME=$(hostname -I | awk '{print $1}')   # IP locale auto-détectée
PHP_VERSION="8.1"

echo ""
echo -e "${BOLD}${BLUE}"
echo "  ██╗     ███████╗███╗   ███╗██████╗ "
echo "  ██║     ██╔════╝████╗ ████║██╔══██╗"
echo "  ██║     █████╗  ██╔████╔██║██████╔╝"
echo "  ██║     ██╔══╝  ██║╚██╔╝██║██╔═══╝ "
echo "  ███████╗███████╗██║ ╚═╝ ██║██║     "
echo "  ╚══════╝╚══════╝╚═╝     ╚═╝╚═╝     "
echo -e "${NC}"
echo -e "  ${BOLD}Ubuntu + Nginx + MySQL + PHP — Auto-Installer${NC}"
echo -e "  Serveur cible : ${YELLOW}$SERVER_NAME${NC}"
echo ""

# ─────────────────────────────────────────────
#  ÉTAPE 1 — MISE À JOUR SYSTÈME
# ─────────────────────────────────────────────
step "ÉTAPE 1 — Mise à jour du système"
apt update -qq && apt upgrade -y -qq
success "Système mis à jour"

# ─────────────────────────────────────────────
#  ÉTAPE 2 — INSTALLATION NGINX
# ─────────────────────────────────────────────
step "ÉTAPE 2 — Installation de Nginx"
apt install -y -qq nginx
systemctl start nginx
systemctl enable nginx
success "Nginx installé et démarré"

# ─────────────────────────────────────────────
#  ÉTAPE 3 — INSTALLATION PHP
# ─────────────────────────────────────────────
step "ÉTAPE 3 — Installation de PHP $PHP_VERSION"
apt install -y -qq php${PHP_VERSION}-fpm php${PHP_VERSION}-mysql php${PHP_VERSION}-cli php${PHP_VERSION}-mbstring php${PHP_VERSION}-xml
systemctl start php${PHP_VERSION}-fpm
systemctl enable php${PHP_VERSION}-fpm
PHP_ACTUAL=$(php -r "echo PHP_VERSION;")
success "PHP $PHP_ACTUAL installé"

# ─────────────────────────────────────────────
#  ÉTAPE 4 — INSTALLATION MYSQL
# ─────────────────────────────────────────────
step "ÉTAPE 4 — Installation de MySQL"
apt install -y -qq mysql-server

# Sécurisation automatique MySQL
mysql --user=root <<EOF
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${ROOT_PASS}';
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
EOF

success "MySQL installé et sécurisé"

# ─────────────────────────────────────────────
#  ÉTAPE 5 — CRÉATION BASE DE DONNÉES
# ─────────────────────────────────────────────
step "ÉTAPE 5 — Création de la base de données"
mysql --user=root --password="${ROOT_PASS}" <<EOF
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
EOF

success "Base '${DB_NAME}' créée, utilisateur '${DB_USER}' configuré"

# ─────────────────────────────────────────────
#  ÉTAPE 6 — CRÉATION DE LA TABLE CONTACTS
# ─────────────────────────────────────────────
step "ÉTAPE 6 — Création de la table contacts"
mysql --user="${DB_USER}" --password="${DB_PASS}" "${DB_NAME}" <<EOF
CREATE TABLE IF NOT EXISTS contacts (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    nom        VARCHAR(100)  NOT NULL,
    email      VARCHAR(150)  NOT NULL,
    message    TEXT          NOT NULL,
    date_envoi DATETIME      DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
EOF

success "Table 'contacts' créée"

# ─────────────────────────────────────────────
#  ÉTAPE 7 — CRÉATION DES FICHIERS DU SITE
# ─────────────────────────────────────────────
step "ÉTAPE 7 — Création des fichiers du site web"
mkdir -p "${SITE_DIR}"

# ── index.php (formulaire) ──────────────────
cat > "${SITE_DIR}/index.php" <<'PHPEOF'
<!DOCTYPE html>
<html lang="fr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Formulaire de contact</title>
    <style>
        * { box-sizing: border-box; margin: 0; padding: 0; }
        body {
            font-family: 'Segoe UI', sans-serif;
            background: #f0f2f5;
            display: flex;
            justify-content: center;
            align-items: center;
            min-height: 100vh;
        }
        .card {
            background: white;
            padding: 40px;
            border-radius: 12px;
            box-shadow: 0 4px 20px rgba(0,0,0,0.1);
            width: 100%;
            max-width: 500px;
        }
        h2 {
            color: #2d3748;
            margin-bottom: 24px;
            font-size: 1.6rem;
            border-left: 4px solid #4299e1;
            padding-left: 12px;
        }
        label {
            display: block;
            margin-bottom: 6px;
            color: #4a5568;
            font-weight: 600;
            font-size: 0.9rem;
        }
        input, textarea {
            width: 100%;
            padding: 10px 14px;
            border: 2px solid #e2e8f0;
            border-radius: 8px;
            font-size: 1rem;
            margin-bottom: 18px;
            transition: border-color 0.2s;
            outline: none;
        }
        input:focus, textarea:focus { border-color: #4299e1; }
        textarea { height: 130px; resize: vertical; }
        button {
            width: 100%;
            padding: 12px;
            background: #4299e1;
            color: white;
            border: none;
            border-radius: 8px;
            font-size: 1rem;
            font-weight: 600;
            cursor: pointer;
            transition: background 0.2s;
        }
        button:hover { background: #3182ce; }
        .success {
            background: #c6f6d5;
            color: #276749;
            padding: 12px 16px;
            border-radius: 8px;
            margin-bottom: 18px;
            font-weight: 600;
        }
        .error {
            background: #fed7d7;
            color: #9b2c2c;
            padding: 12px 16px;
            border-radius: 8px;
            margin-bottom: 18px;
            font-weight: 600;
        }
    </style>
</head>
<body>
    <div class="card">
        <h2>📬 Formulaire de contact</h2>

        <?php
        $msg = '';
        $type = '';
        if ($_SERVER['REQUEST_METHOD'] === 'POST') {
            require_once 'traitement.php';
            list($type, $msg) = traiter_formulaire($_POST);
        }
        if ($msg): ?>
            <div class="<?= $type ?>"><?= $msg ?></div>
        <?php endif; ?>

        <form method="POST" action="">
            <label for="nom">Nom complet</label>
            <input type="text" id="nom" name="nom" placeholder="Jean Dupont" required>

            <label for="email">Adresse email</label>
            <input type="email" id="email" name="email" placeholder="jean@exemple.com" required>

            <label for="message">Message</label>
            <textarea id="message" name="message" placeholder="Votre message..." required></textarea>

            <button type="submit">Envoyer le message</button>
        </form>
    </div>
</body>
</html>
PHPEOF

# ── traitement.php (logique PHP + PDO) ──────
cat > "${SITE_DIR}/traitement.php" <<PHPEOF
<?php
function traiter_formulaire(array \$post): array {
    \$host = 'localhost';
    \$db   = '${DB_NAME}';
    \$user = '${DB_USER}';
    \$pass = '${DB_PASS}';

    \$nom     = trim(htmlspecialchars(\$post['nom']     ?? ''));
    \$email   = trim(htmlspecialchars(\$post['email']   ?? ''));
    \$message = trim(htmlspecialchars(\$post['message'] ?? ''));

    if (empty(\$nom) || empty(\$email) || empty(\$message)) {
        return ['error', '⚠️ Tous les champs sont obligatoires.'];
    }
    if (!filter_var(\$email, FILTER_VALIDATE_EMAIL)) {
        return ['error', '⚠️ Adresse email invalide.'];
    }

    try {
        \$pdo = new PDO(
            "mysql:host=\$host;dbname=\$db;charset=utf8mb4",
            \$user, \$pass,
            [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]
        );
        \$stmt = \$pdo->prepare(
            "INSERT INTO contacts (nom, email, message) VALUES (:nom, :email, :message)"
        );
        \$stmt->execute([':nom' => \$nom, ':email' => \$email, ':message' => \$message]);
        return ['success', '✅ Message envoyé avec succès ! Nous vous répondrons bientôt.'];
    } catch (PDOException \$e) {
        error_log("DB Error: " . \$e->getMessage());
        return ['error', '❌ Erreur serveur. Veuillez réessayer plus tard.'];
    }
}
PHPEOF

# ── admin.php (liste des messages reçus) ────
cat > "${SITE_DIR}/admin.php" <<PHPEOF
<?php
// ⚠️  PROTÉGEZ CETTE PAGE EN PRODUCTION (authentification, .htpasswd, etc.)
\$host = 'localhost';
\$db   = '${DB_NAME}';
\$user = '${DB_USER}';
\$pass = '${DB_PASS}';

try {
    \$pdo = new PDO("mysql:host=\$host;dbname=\$db;charset=utf8mb4", \$user, \$pass,
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    \$contacts = \$pdo->query("SELECT * FROM contacts ORDER BY date_envoi DESC")->fetchAll(PDO::FETCH_ASSOC);
} catch (PDOException \$e) {
    die("Erreur BDD : " . htmlspecialchars(\$e->getMessage()));
}
?>
<!DOCTYPE html>
<html lang="fr">
<head>
    <meta charset="UTF-8">
    <title>Administration — Messages reçus</title>
    <style>
        body { font-family: 'Segoe UI', sans-serif; background: #f7fafc; padding: 30px; }
        h2 { color: #2d3748; margin-bottom: 20px; }
        table { width: 100%; border-collapse: collapse; background: white;
                border-radius: 10px; overflow: hidden;
                box-shadow: 0 2px 10px rgba(0,0,0,0.08); }
        th { background: #4299e1; color: white; padding: 12px 16px; text-align: left; }
        td { padding: 11px 16px; border-bottom: 1px solid #e2e8f0; color: #4a5568; }
        tr:hover td { background: #ebf8ff; }
        .badge { background: #c6f6d5; color: #276749; padding: 2px 8px;
                 border-radius: 12px; font-size: 0.8rem; font-weight: 600; }
    </style>
</head>
<body>
    <h2>📋 Messages reçus <span class="badge"><?= count(\$contacts) ?></span></h2>
    <?php if (empty(\$contacts)): ?>
        <p style="color:#718096">Aucun message pour l'instant.</p>
    <?php else: ?>
    <table>
        <thead>
            <tr><th>#</th><th>Nom</th><th>Email</th><th>Message</th><th>Date</th></tr>
        </thead>
        <tbody>
        <?php foreach (\$contacts as \$c): ?>
            <tr>
                <td><?= \$c['id'] ?></td>
                <td><?= htmlspecialchars(\$c['nom']) ?></td>
                <td><?= htmlspecialchars(\$c['email']) ?></td>
                <td><?= nl2br(htmlspecialchars(\$c['message'])) ?></td>
                <td><?= \$c['date_envoi'] ?></td>
            </tr>
        <?php endforeach; ?>
        </tbody>
    </table>
    <?php endif; ?>
</body>
</html>
PHPEOF

chown -R www-data:www-data "${SITE_DIR}"
chmod -R 755 "${SITE_DIR}"
success "Fichiers du site créés dans ${SITE_DIR}"

# ─────────────────────────────────────────────
#  ÉTAPE 8 — CONFIGURATION NGINX
# ─────────────────────────────────────────────
step "ÉTAPE 8 — Configuration Nginx"

cat > /etc/nginx/sites-available/monsite <<NGINXEOF
server {
    listen 80;
    server_name ${SERVER_NAME};
    root ${SITE_DIR};
    index index.php index.html;

    # Compression gzip
    gzip on;
    gzip_types text/plain text/css application/json application/javascript text/xml;

    location / {
        try_files \$uri \$uri/ =404;
    }

    location ~ \.php$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php${PHP_VERSION}-fpm.sock;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        include fastcgi_params;
    }

    # Bloquer l'accès aux fichiers cachés
    location ~ /\. {
        deny all;
    }

    # Logs
    access_log /var/log/nginx/monsite_access.log;
    error_log  /var/log/nginx/monsite_error.log;
}
NGINXEOF

# Désactiver le site par défaut, activer le nôtre
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/monsite /etc/nginx/sites-enabled/monsite

nginx -t && systemctl reload nginx
success "Nginx configuré pour ${SERVER_NAME}"

# ─────────────────────────────────────────────
#  ÉTAPE 9 — PARE-FEU UFW
# ─────────────────────────────────────────────
step "ÉTAPE 9 — Configuration du pare-feu (UFW)"
apt install -y -qq ufw
ufw --force reset
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 'Nginx Full'
ufw --force enable
success "Pare-feu UFW activé (SSH + HTTP/HTTPS autorisés)"

# ─────────────────────────────────────────────
#  ÉTAPE 10 — VÉRIFICATION FINALE
# ─────────────────────────────────────────────
step "ÉTAPE 10 — Vérification des services"

check_service() {
    if systemctl is-active --quiet "$1"; then
        success "$1 → actif ✅"
    else
        warn "$1 → INACTIF ⚠️"
    fi
}

check_service nginx
check_service "php${PHP_VERSION}-fpm"
check_service mysql

# ─────────────────────────────────────────────
#  RÉSUMÉ FINAL
# ─────────────────────────────────────────────
echo ""
echo -e "${BOLD}${GREEN}╔══════════════════════════════════════════════╗"
echo -e "║        INSTALLATION TERMINÉE AVEC SUCCÈS     ║"
echo -e "╚══════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  🌐 Formulaire de contact : ${YELLOW}http://${SERVER_NAME}/${NC}"
echo -e "  📋 Page admin (messages) : ${YELLOW}http://${SERVER_NAME}/admin.php${NC}"
echo ""
echo -e "  🗄️  Base de données  : ${CYAN}${DB_NAME}${NC}"
echo -e "  👤 Utilisateur MySQL : ${CYAN}${DB_USER}${NC}"
echo -e "  🔑 Mot de passe      : ${CYAN}${DB_PASS}${NC}"
echo ""
echo -e "  📁 Fichiers du site  : ${CYAN}${SITE_DIR}${NC}"
echo -e "  📄 Logs Nginx        : ${CYAN}/var/log/nginx/monsite_*.log${NC}"
echo ""
echo -e "  ${YELLOW}⚠️  PENSEZ À :${NC}"
echo -e "     • Changer les mots de passe dans ce script"
echo -e "     • Protéger /admin.php par un mot de passe"
echo -e "     • Installer un certificat SSL (certbot) si vous avez un domaine"
echo -e "     • Supprimer info.php après tests"
echo ""
