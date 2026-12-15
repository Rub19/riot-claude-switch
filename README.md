# Riot Switch

Petit widget Windows pour passer d’un compte Riot à l’autre en un clic (VALORANT, League of Legends, Riot Client).

## Installation et mise à jour

Double-clique sur **Installer Riot Switch x.y.z.cmd**. C’est le même fichier pour installer et pour mettre à jour : il ferme l’ancienne version, la remplace et **garde tes comptes**. Si tu avais coupé « Lancer avec Windows », ça reste coupé.

Ensuite, plus besoin de renvoyer le fichier : quand une nouvelle version sort, une bulle s’affiche et le widget montre **« Version x.y.z disponible — Installer »**. Un clic et c’est à jour.

Riot Switch apparaît dans la zone de notification (à côté de l’heure). Tu le trouves aussi en tapant « Riot Switch » dans le menu Démarrer.

> Windows peut afficher « Windows a protégé votre ordinateur » : clique sur **Informations complémentaires → Exécuter quand même**. Le code est lisible en ouvrant le fichier avec le Bloc-notes.

## Utilisation

- **Clic sur l’icône** ou **Ctrl+Alt+R** depuis n’importe où : ouvre ou ferme le widget.
- **+** : tape un nom (ou laisse vide pour prendre ton pseudo Riot), Entrée. Le Riot Client s’ouvre déconnecté : connecte-toi avec **« Rester connecté »** coché, le compte est ajouté automatiquement.
- **Clic sur un compte** : bascule dessus (ou touches **1 à 9**).
- Au survol d’un compte : **étiquette** pour choisir un tag (Main, Smurf, Alt) et un rang (Iron → Radiant), **crayon** pour renommer, **corbeille** (deux clics) pour supprimer. Reclique sur un tag ou un rang pour l’enlever.
- **Ouvrir ensuite** : ce qui se lance après une bascule (Client, VALORANT ou LoL).
- **Lancer avec Windows** : active ou coupe le démarrage automatique.
- **Apparaître hors ligne** : tes amis te voient hors ligne, mais tu gardes ta liste d’amis, les messages, le groupe et le chat en partie. Ça se change à tout moment, même en pleine partie. Le choix est gardé : tant que l’interrupteur reste activé, tu restes hors ligne aux prochains démarrages, même si tu lances le jeu sans passer par le widget (il le relance en hors ligne). Clique sur le compte actif pour lancer le jeu. Riot Switch fait passer le chat par un petit relais sur ton PC (même principe que [Deceive](https://github.com/molenzwiebel/Deceive)) ; si le relais n’est pas disponible, il utilise Deceive. Un contact **Ethone** apparaît dans ta liste d’amis : il te prévient de ton statut, et tu peux lui écrire « on », « off » ou « mobile » pour changer depuis le jeu.
- **Échap** ferme le widget, le bouton ⏻ quitte l’app.

La bascule est refusée pendant une partie en cours.

## Comment ça marche

Aucun mot de passe n’est demandé ni stocké. Riot Switch copie la session « Rester connecté » du Riot Client (`%LOCALAPPDATA%\Riot Games\Riot Client\Data`) dans `%APPDATA%\RiotSwitch\<nom du compte>`, puis la remet en place quand tu choisis ce compte. Chaque session est reconnue par l’identifiant du compte Riot : si tu changes de compte directement dans le Riot Client, Riot Switch ne l’écrase plus sur un autre.

Ces copies donnent accès à tes comptes, comme le Riot Client lui-même : ne partage jamais le dossier `%APPDATA%\RiotSwitch`.

## Désinstallation

Paramètres Windows → Applications → **Riot Switch** → Désinstaller. Tes comptes restent dans `%APPDATA%\RiotSwitch` : supprime ce dossier pour tout effacer.

---

Riot Switch n’est ni affilié ni approuvé par Riot Games. VALORANT, League of Legends et Riot Games sont des marques de Riot Games, Inc.
