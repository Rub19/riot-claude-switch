<!-- ░░ HEADER ░░ -->
<div align="center">
  <img src="https://capsule-render.vercel.app/api?type=waving&color=0:0d1117,50:38BDF8,100:0d1117&height=110&section=header" width="100%" />

  <h1>Riot &amp; Claude Switch</h1>
  <p><strong>Deux widgets Windows légers pour passer d'un compte à l'autre en un clic</strong></p>

  <img src="https://readme-typing-svg.demolab.com?font=JetBrains+Mono&size=14&pause=1400&color=38BDF8&center=true&vCenter=true&width=460&lines=Riot+Switch+%3A+VALORANT+%26+LoL;Claude+Switch+%3A+Claude+Desktop;Mode+hors+ligne+integre+pour+Riot;Aucun+mot+de+passe+stocke" alt="Riot et Claude Switch" />

  <br/><br/>

  <p>
    <a href="https://github.com/Rub19/riot-claude-switch/releases/latest">
      <img src="https://img.shields.io/badge/Riot%20Switch-Télécharger-0d1117?style=for-the-badge&logo=riotgames&logoColor=38BDF8&labelColor=161b22" alt="Télécharger Riot Switch" />
    </a>
    <a href="https://github.com/Rub19/riot-claude-switch/releases/tag/claude-v2.1.1">
      <img src="https://img.shields.io/badge/Claude%20Switch-Télécharger-0d1117?style=for-the-badge&logo=claude&logoColor=38BDF8&labelColor=161b22" alt="Télécharger Claude Switch" />
    </a>
    <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0d1117?style=for-the-badge&logo=windows&logoColor=38BDF8&labelColor=161b22" alt="Windows" />
    <img src="https://img.shields.io/badge/PowerShell-Widget%20Tray-0d1117?style=for-the-badge&logo=powershell&logoColor=38BDF8&labelColor=161b22" alt="PowerShell" />
  </p>

  <p>
    <img src="https://skillicons.dev/icons?i=powershell,windows" alt="Stack" />
  </p>
</div>

<br/>

| Widget | Pour | Raccourci | Télécharger |
| :--- | :--- | :--- | :--- |
| **[Riot Switch](#riot-switch)** | VALORANT, League of Legends, Riot Client | `Ctrl+Alt+R` | [Dernière version](https://github.com/Rub19/riot-claude-switch/releases/latest) |
| **[Claude Switch](#claude-switch)** | Claude Desktop, Claude Code dans l'app | `Ctrl+Alt+C` | [Version 2.1.1](https://github.com/Rub19/riot-claude-switch/releases/tag/claude-v2.1.1) |

Les deux sont indépendants : installe celui que tu veux, ou les deux.

> Windows peut afficher « Windows a protégé votre ordinateur » : clique sur **Informations complémentaires → Exécuter quand même**. Le code est entièrement lisible en ouvrant le fichier dans un éditeur de texte.

<br/>

# Riot Switch

### Installation et mise à jour

Double-clique sur `Installer Riot Switch x.y.z.cmd`. C'est le même fichier pour installer et pour mettre à jour : il ferme l'ancienne version, la remplace et **garde tes comptes**. Si tu avais coupé « Lancer avec Windows », le réglage est conservé.

Ensuite, plus besoin de relancer un fichier manuellement : lorsqu'une nouvelle version sort, une bulle s'affiche et le widget propose **« Version x.y.z disponible — Installer »**. Un clic suffit.

Riot Switch apparaît dans la zone de notification (à côté de l'heure) et dans le menu Démarrer.

<br/>

### Utilisation

| Action | Contrôle / Comportement |
| :--- | :--- |
| Ouvrir / fermer le widget | Clic sur l'icône tray ou `Ctrl+Alt+R` depuis n'importe où (`Échap` pour fermer, `⏻` pour quitter) |
| Ajouter un compte | Bouton **+** → saisis un nom (ou Entrée pour garder ton pseudo Riot), puis connecte-toi au Riot Client avec **« Rester connecté »** coché |
| Basculer de compte | Clic sur un compte, touches **1 à 9** dans l'ordre de la liste, ou **clic droit sur l'icône tray** *(bascule refusée pendant une partie en cours)* |
| Lancer le jeu | Bouton du **compte actif**, en haut du widget, avec son état (en ligne, invisible, en jeu, fermé) |
| Personnaliser un compte | **« … »** ou clic droit : type (Main, Smurf, Alt), rang, jeu à lancer pour ce compte, copie du Riot ID, renommer, supprimer (annulable pendant 8 s) |
| Vraies images | Ta carte de joueur VALORANT et ton fond de profil LoL, avec l’icône de chaque compte. LoL est relevé quand le client LoL est ouvert, puis gardé |
| Rang automatique | Rang VALORANT de l’acte en cours, points (RR) et gain de la dernière partie classée, pour tous tes comptes, sans lancer le jeu |
| Reconnexion nécessaire | Riot a refusé la session gardée : clique sur le compte et reconnecte-toi une fois avec **« Rester connecté »**, elle est réenregistrée toute seule |
| Jeu à lancer | Ce qui s'ouvre après une bascule (Client, VALORANT ou League of Legends), pour les comptes sans choix propre |
| Lancer avec Windows | Active ou coupe le démarrage automatique |

#### Mode « Apparaître hors ligne »

Tes amis te voient hors ligne tout en conservant ta liste d'amis, les messages, le groupe et le chat en partie. L'option est activable à tout moment, même en pleine partie, et mémorisée aux démarrages suivants (même si tu lances le jeu sans passer par le widget).

Riot Switch fait passer le chat par un petit relais local sur ton PC (même principe que [Deceive](https://github.com/molenzwiebel/Deceive) ; s'il est indisponible, Deceive est utilisé en secours). Un contact **Ethone** apparaît dans ta liste d'amis : il indique ton statut et accepte les messages `on`, `off` ou `mobile` pour changer d'état directement depuis le jeu.

<br/>

### Fonctionnement et sécurité

Aucun mot de passe n'est demandé ni stocké. Riot Switch copie la session « Rester connecté » du Riot Client (`%LOCALAPPDATA%\Riot Games\Riot Client\Data`) dans `%APPDATA%\RiotSwitch\<nom du compte>`, puis la remet en place lors de la bascule.

Pour les images et les rangs, le widget interroge les serveurs de Riot avec la session déjà ouverte sur ton PC. Cette session n'est envoyée à personne d'autre. Les images viennent de valorant-api.com et communitydragon.org, qui ne reçoivent que le numéro de l'image, et sont gardées dans `%APPDATA%\RiotSwitch\.profils`.

Chaque session est reconnue par l'identifiant du compte Riot : si tu changes de compte directement dans le Riot Client, Riot Switch ne l'écrase pas sur un autre profil.

> Ces copies donnent accès à tes comptes au même titre que le Riot Client : **ne partage jamais** le dossier `%APPDATA%\RiotSwitch`.

### Désinstallation

Paramètres Windows → Applications → **Riot Switch** → Désinstaller. Tes comptes restent dans `%APPDATA%\RiotSwitch` (supprime ce dossier pour tout effacer).

<br/>

# Claude Switch

### Installation

Double-clique sur `Installer Claude Switch x.y.z.cmd`. C'est le même fichier pour installer et pour mettre à jour : il remplace l'ancienne version et **garde tes comptes**. Claude Switch ne se met pas à jour tout seul : les nouvelles versions sont dans les [Releases](https://github.com/Rub19/riot-claude-switch/releases).

### Utilisation

| Action | Contrôle / Comportement |
| :--- | :--- |
| Ouvrir / fermer le widget | Clic sur l'icône tray ou `Ctrl+Alt+C` depuis n'importe où (`Échap` pour fermer, `⏻` pour quitter) |
| Ajouter le premier compte | Bouton **+** → tape un nom, Entrée : le compte déjà connecté dans Claude est enregistré, sans reconnexion |
| Ajouter les suivants | Bouton **+** : Claude se rouvre déconnecté, connecte-toi à l'autre compte, il est ajouté tout seul |
| Basculer de compte | Clic sur un compte, touches **1 à 9**, ou **clic droit sur l'icône tray**. Claude se ferme et se rouvre sur ce compte |
| Sessions Claude Code ouvertes | Le widget te prévient et attend un second clic avant de les couper |
| Limite d'utilisation | Pourcentage déjà utilisé sur 5 heures et sur la semaine, pour chaque compte, avec l'heure de la dernière mesure faite par Claude |
| Personnaliser un compte | **« … »** ou clic droit : renommer, supprimer (annulable pendant 8 s) |
| Lancer avec Windows | Active ou coupe le démarrage automatique |

### Fonctionnement et sécurité

Aucun mot de passe n'est demandé ni stocké, et Claude Switch n'envoie rien sur internet. Il copie ce qui relie l'app Claude à ton compte (cookies, stockage local et jetons de connexion) dans `%APPDATA%\ClaudeSwitch\<nom du compte>`, puis le remet en place lors de la bascule. Si une bascule échoue, le compte de départ est remis. Tes autres réglages de l'app ne changent pas.

> Ces copies donnent accès à tes comptes au même titre que l'app Claude : **ne partage jamais** le dossier `%APPDATA%\ClaudeSwitch`.

### Désinstallation

Paramètres Windows → Applications → **Claude Switch** → Désinstaller. Tes comptes restent dans `%APPDATA%\ClaudeSwitch` (supprime ce dossier pour tout effacer).

<br/>

## Structure du dépôt

| Fichier | Rôle |
| :--- | :--- |
| `RiotSwitch.ps1`, `install.ps1` | Riot Switch : application et installation |
| `claude-switch/` | Claude Switch : application, installation et tests |
| `build.ps1` | Fabrique l'installeur (`-App Riot` ou `-App Claude`) |
| `release.ps1` | Publie une version (`-App Riot` ou `-App Claude`) |
| `cert.ps1`, `cert.vbs` | Renouvelle le certificat du mode hors ligne |
| `tests/` | Tests de Riot Switch |

---

*Riot Switch n'est ni affilié ni approuvé par Riot Games. VALORANT, League of Legends et Riot Games sont des marques de Riot Games, Inc. Claude Switch n'est ni affilié ni approuvé par Anthropic. Claude est une marque d'Anthropic, PBC.*

## Comment fonctionne une bascule

```mermaid
flowchart LR
    A[Compte A actif] --> S[Copie de la session A<br/>dans %APPDATA%]
    S --> R[Restauration de la session B]
    R --> B[Application relancée<br/>sur le compte B]
```

<br/>

<!-- ░░ FOOTER ░░ -->
<div align="center">
  <br/>
  <img src="https://capsule-render.vercel.app/api?type=waving&color=0:0d1117,50:38BDF8,100:0d1117&height=80&section=footer" width="100%" />
</div>
