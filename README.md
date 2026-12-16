# MetalEmacs

**MetalEmacs** est une distribution Emacs personnalisée et multiplateforme, conçue à l'origine pour les étudiants de mes cours en traitement automatique du langage (TAL) à l'Université Laval. *Metal* est l'acronyme de **M**on **E**nvironnement pour le **T**raitement **A**utomatique du **L**angage.

> [!IMPORTANT]
> **La mise à jour de MetalEmacs échoue ?** C'est normal pour les versions
> installées avant le 15 décembre 2026 : l'ancienne commande de mise à jour
> ne peut pas récupérer la version actuelle. Fermez Emacs, ouvrez un terminal
> (PowerShell sous Windows) et lancez ces deux commandes, l'une après l'autre :
>
> ```
> git -C "$HOME/.emacs.d" fetch origin
> git -C "$HOME/.emacs.d" reset --hard origin/main
> ```
>
> Relancez ensuite Emacs. Cette opération n'est à faire qu'une fois. Comme lors
> d'une mise à jour habituelle, vos fichiers personnels (`perso.el`,
> `metal-prefs.el`, `metal-custom.el`, `.authinfo`) sont conservés, mais les
> modifications apportées aux fichiers de MetalEmacs sont écrasées.

## Manuel de référence

### [Ouvrir le manuel (PDF)](https://github.com/JacquesLadouceur/metalemacs/blob/main/MetalEmacs-Guide.pdf)

Le manuel explique l'installation, les notions de base d'Emacs et chaque partie de MetalEmacs : Python, Prolog, Org-mode, Quarto, présentations, calendrier, agents IA, notes et signets. On peut aussi le [télécharger](https://github.com/JacquesLadouceur/metalemacs/raw/main/MetalEmacs-Guide.pdf).

## Installer ou désinstaller

| Système          | Installation                                   | Désinstallation                                          |
|------------------|------------------------------------------------|----------------------------------------------------------|
| macOS            | [Installer](#macos)                            | [Désinstaller](#désinstaller-sous-macos-ou-linux)        |
| Windows          | [Installer](#windows)                          | [Désinstaller](#désinstaller-sous-windows)               |
| Linux / ChromeOS | [Installer](#chromeos--linux)                  | [Désinstaller](#désinstaller-sous-macos-ou-linux)        |

J'ai assemblé un ensemble de paquets Emacs (*packages*) qui couvrent toutes les tâches requises pour la réalisation d'un projet ou d'une étude de cas en TAL :

- Analyse, observations et annotations de textes
- Prise de notes
- Programmation en Python et Prolog
- Installation d'un environnement Python préconfiguré pour le TAL
- Création de diagrammes
- Rédaction d'un rapport technique (en Org-mode ou Quarto)
- Préparation de présentations
- Assistance par agents IA, intégrée aux barres d'outils

![Tableau de bord MetalEmacs 1.1](docs/images/tableau-de-bord.png)
*Tableau de bord à l'ouverture : accès rapide aux fonctions principales et aux fichiers récents.*

Le tout est organisé dans une interface unifiée qui comprend :

- **Tableau de bord**
- **Explorateur de fichiers** (Treemacs)
- **Assistant d'installation interactif** pour les outils externes
- **Agents IA**, avec profils par mode et révision des modifications dans Ediff
- **Prompts structurés** : programmation en Prolog et en Python à partir d'une consigne rédigée en Org
- **Comparaison de deux documents**, bloc par bloc
- **Visualisation et annotation de documents PDF** intégrées
- **Calendrier** avec import ICS
- **Synchronisation iOS** d'Org-mode via iCloud (Beorg ou autre application)
- **Corbeille interne** avec restauration
- **Mises à jour** depuis GitHub

## Plateformes supportées

- **macOS Ventura (13)** ou plus récent — Apple Silicon et Intel
- **Windows 10/11**
- **Linux/ChromeOS** (Debian/Ubuntu)

## Prérequis communs

Quelle que soit la plateforme, MetalEmacs nécessite :

- **Emacs 29 ou plus récent**
- **Git** (pour le clonage et les mises à jour)
- Environ **2 Go d'espace disque**
- Une connexion Internet pour le premier démarrage (5 à 15 minutes selon la bande passante)

> [!IMPORTANT]
> **Laisser l'Assistant installer les outils qu'il gère.** Un outil déjà installé par une autre voie — site de l'éditeur, `winget`, Chocolatey — ne se trouve pas à l'emplacement attendu par l'Assistant. Bien que celui-ci le *détecte* et l'affiche comme installé, il ne retrouve pas ensuite les composants nécessaires. Le cas se pose surtout sous Windows avec **MSYS2** et **Quarto**.
>
> Cet avertissement ne vise pas Emacs ni Git : ce sont des prérequis, que le script d'installation pose lui-même.

## Installation

L'installation se fait en deux étapes :

1. **Installer MetalEmacs** : Emacs, ses prérequis (Git, gestionnaire de paquets) et la configuration MetalEmacs dans `.emacs.d`. Un script le fait en une seule commande.
2. **Installer les outils** dont vous aurez besoin (Python, Prolog, Quarto, PDF, agents IA…). Cette étape se fait depuis **l'Assistant**, à l'intérieur de MetalEmacs.

### Étape 1 — Installer MetalEmacs

Choisir la commande de votre système ci-dessous. Le script prépare le système, installe les prérequis et Emacs, puis clone MetalEmacs dans `.emacs.d`. On peut le relancer sans risque pour compléter ou réparer une installation. Un `.emacs.d` déjà présent est renommé en `.emacs.d.sauvegarde-<date>`, jamais écrasé.

Une fois le script terminé, lancer Emacs. Le premier démarrage télécharge les paquets et prend 5 à 15 minutes. Passer ensuite à l'[étape 2](#étape-2--installer-les-outils-avec-lassistant).

#### macOS

> [!NOTE]
> Sur macOS, la touche `Option` correspond à `M` dans Emacs (par exemple `M-x` = `Option-x`).

Dans le Terminal :

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/install.sh)"
```

Le script installe Homebrew (avec les outils de ligne de commande Xcode), l'ajoute au `PATH`, installe Emacs (`emacs-plus-app`) et clone MetalEmacs. Le mot de passe administrateur est demandé une fois, pour Homebrew.

> [!WARNING]
> Utiliser la commande telle quelle, et non la forme `curl … | bash` : l'installateur de Homebrew a besoin du clavier.

Si un `Emacs.app` installé par une autre voie se trouve déjà dans `/Applications`, le script s'arrête : mettez-le à la corbeille, puis relancez la commande.

#### Windows

> [!NOTE]
> Sur Windows, la touche `Alt` correspond à `M` dans Emacs (par exemple `M-x` = `Alt-x`).

Ouvrir PowerShell **normalement**, et non « en tant qu'administrateur », puis exécuter :

```powershell
irm https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/install.ps1 | iex
```

Le script définit la variable `HOME`, autorise l'exécution des scripts locaux pour votre compte, puis installe [Scoop](https://scoop.sh), 7zip, Git et Emacs, et clone MetalEmacs. Aucun droit d'administrateur n'est requis.

Fermer ensuite PowerShell, puis lancer **Emacs** depuis le menu Démarrer. Selon la version de Windows, il apparaît directement dans la liste des applications ou dans un dossier **Scoop Apps**.

> [!TIP]
> **Un Emacs installé auparavant par `winget`** reste sur le poste, et le menu Démarrer peut lancer le mauvais. Le script le signale ; pour le retirer :
> ```powershell
> winget uninstall GNU.Emacs
> ```

> [!NOTE]
> **MSYS2** n'est plus nécessaire pour lire les PDF : l'Assistant installe le serveur epdfinfo sans lui. Si vous l'installez tout de même depuis l'Assistant, sachez que pendant son installation, MetalEmacs procède à son premier démarrage, qui crée le trousseau de signatures de `pacman`. L'opération prend une à deux minutes sans qu'aucune fenêtre ne s'ouvre : c'est normal, il ne faut pas l'interrompre. La console de l'Assistant indique quand elle est terminée.

#### ChromeOS / Linux

> [!NOTE]
> Sur Linux/ChromeOS, la touche `Alt` correspond à `M` dans Emacs (par exemple `M-x` = `Alt-x`).

1. **Sur Chromebook seulement** :
   - Activer Linux dans **Paramètres → À propos de ChromeOS → Développeurs**
   - Configurer le clavier dans **Paramètres → Appareil → Clavier** :
     - cocher *Traiter les touches de la rangée supérieure comme touches de fonction* (sinon F1–F12 nécessitent la touche Lanceur)
     - remapper *Lanceur* sur *Ctrl* (recommandé pour Emacs)

2. Dans le Terminal :

   ```bash
   bash -c "$(curl -fsSL https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/install.sh)"
   ```

   Le script met le système à jour et installe Emacs, Git, les polices et les outils de compilation de pdf-tools. Sous Debian 12, il passe par les *backports*, puisque le dépôt principal n'offre qu'Emacs 28. Il clone ensuite MetalEmacs. Le mot de passe est demandé par `sudo`.

   Seules Debian et Ubuntu sont prises en charge. Il faut Emacs 29 ou plus récent : sous Ubuntu 22.04, passer à 24.04 ou installer Emacs par `sudo snap install emacs --classic`.

3. Lancer Emacs depuis le lanceur d'applications.

#### Sans le script

<details>
<summary>L'étape 1 commande par commande, pour qui préfère ne pas lancer le script</summary>

Ces commandes font exactement ce que fait le script : elles installent Emacs et ses prérequis, puis clonent MetalEmacs. Les outils, eux, s'installent toujours depuis l'Assistant (étape 2).

Si `.emacs.d` existe déjà, le renommer d'abord :

```bash
mv ~/.emacs.d ~/.emacs.d.bak      # Windows : Rename-Item $HOME\.emacs.d .emacs.d.bak
```

**macOS**

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
# Suivre les instructions « Next steps » pour ajouter Homebrew au PATH,
# puis fermer et rouvrir le Terminal.
brew tap d12frosted/emacs-plus
brew trust d12frosted/emacs-plus    # Homebrew 6.0+ (dépôts non officiels)
brew install --cask emacs-plus-app
git clone https://github.com/JacquesLadouceur/metalemacs.git ~/.emacs.d
```

**Windows** (PowerShell ouvert normalement)

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
[Environment]::SetEnvironmentVariable('HOME', $env:USERPROFILE, 'User')
[Environment]::SetEnvironmentVariable('SCOOP', "$env:USERPROFILE\scoop", 'User')
$env:SCOOP = "$env:USERPROFILE\scoop"
irm get.scoop.sh | iex
scoop install 7zip git
scoop bucket add extras
scoop install extras/emacs
git clone https://github.com/JacquesLadouceur/metalemacs.git $env:USERPROFILE\.emacs.d
```

**Debian 13 (Trixie) ou Ubuntu 24.04+**

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y emacs git curl fonts-noto fonts-firacode fonts-hack \
    build-essential libpng-dev zlib1g-dev \
    libpoppler-glib-dev libpoppler-private-dev
git clone https://github.com/JacquesLadouceur/metalemacs.git ~/.emacs.d
```

**Debian 12 (Bookworm)** : même chose, mais Emacs vient des *backports* :

```bash
echo "deb http://deb.debian.org/debian bookworm-backports main" \
    | sudo tee /etc/apt/sources.list.d/backports.list
sudo apt update
sudo apt install -y -t bookworm-backports emacs
```

</details>

### Étape 2 — Installer les outils avec l'Assistant

Une fois MetalEmacs démarré, ouvrir l'**Assistant** et installer les outils dont vous aurez besoin :

- Miniconda et l'environnement Python TAL
- SWI-Prolog
- Quarto (documents et présentations)
- Poppler, pdf-tools et le serveur epdfinfo (annotation de PDF)
- Node.js et les agents IA
- etc.

L'**Assistant** détecte automatiquement la plateforme et l'état de chaque dépendance. Il suffit de cliquer pour installer ou désinstaller — aucune commande shell à taper.

![Assistant d'installation](docs/images/assistant.png)
*Assistant d'installation : détection automatique des dépendances, installation en un clic et adaptation à la plateforme.*

Chaque installation s'affiche dans une **console** au bas de la fenêtre, dont la sortie défile en temps réel. Fermer l'onglet de la console referme sa fenêtre.

Le bouton **Rafraîchir** relit l'état réel du système. C'est lui qu'il faut utiliser après avoir installé quelque chose hors de MetalEmacs, ou après avoir terminé un installateur qui s'ouvre dans sa propre fenêtre — celui de Node.js sur macOS, par exemple.

#### Les agents IA

L'Assistant gère aussi l'installation et l'authentification d'agents IA — **Claude**, **ChatGPT** et **Antigravity**.

Ces agents ne s'utilisent pas en ligne de commande : une fois installés, ils s'emploient depuis la **barre d'outils**, par des boutons dont les actions s'adaptent au mode du tampon courant. Les modifications que l'agent propose à un fichier sont soumises à révision avant d'être appliquées.

Chacun exige un compte auprès de son propre fournisseur, et pour certains un abonnement payant : MetalEmacs installe l'outil en ligne de commande et gère l'authentification, mais ne fournit aucun accès. L'Assistant affiche pour chaque agent son état d'authentification et ses conditions d'accès.

Un agent est désigné comme **agent par défaut au démarrage** ; le cercle ◯ en début de ligne permet d'en changer. Le bouton **+ Ajouter un autre agent…** ouvre un formulaire pour déclarer un outil en ligne de commande absent du catalogue.

L'accès aux fichiers se règle aussi depuis l'Assistant, mais seulement pour les trois agents du catalogue ; pour un agent ajouté, les autorisations se configurent dans son propre outil.

Le comportement de l'agent dépend d'un **profil** associé au mode du tampon (Python TAL, Prolog TAL, Documents Quarto-Markdown, Documents Org-mode, Texte simple). Les profils fournis se trouvent dans `metal-agent-profils-defaut/` ; on peut les copier pour créer ses propres profils, qui s'ajoutent à ceux du système.

## Mise à jour

Depuis Emacs (recommandé) :

```
M-x metal-mise-a-jour-github
```

Ou en ligne de commande :

```bash
cd ~/.emacs.d           # Sous Windows (PowerShell) : cd $HOME\.emacs.d
git pull
```

Redémarrer ensuite Emacs ; les nouveaux paquets seront téléchargés automatiquement au besoin.

## Désinstallation

Un script retire tout ce que l'installation et l'Assistant ont posé. Il procède par étapes, chacune confirmée séparément :

1. **MetalEmacs** : `.emacs.d` est supprimé, après archivage de vos fichiers personnels qui s'y trouvent (corbeille, notes, calendriers, préférences) dans `Documents/MetalEmacs`. Les lignes ajoutées aux fichiers du shell sont retirées.
2. **Outils de l'Assistant** : Miniconda, Quarto, SWI-Prolog, Poppler, MSYS2, MiKTeX, Node.js, outils des agents IA, etc. Sous Windows, les copies de ces outils installées hors de l'Assistant (winget, installateurs officiels) sont retirées aussi : une désinstallation suivie d'une installation remet donc une ancienne installation de MetalEmacs dans l'état attendu.
3. **Comptes des agents IA** (`.claude`, `.codex`…) : réponse « non » par défaut, car cette étape déconnecte les agents même pour un usage hors de MetalEmacs.
4. **Emacs** et les prérequis posés par le script d'installation.
5. **Homebrew** ou **Scoop** : seulement sur demande explicite, car leur retrait emporte tous les logiciels qu'ils gèrent.

Le dossier `Documents/MetalEmacs` (signets, profils personnels) n'est jamais touché. Fermer Emacs avant de lancer le script.

### Désinstaller sous macOS ou Linux

Dans le Terminal :

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/uninstall.sh)"
```

### Désinstaller sous Windows

Dans PowerShell ouvert normalement :

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/JacquesLadouceur/metalemacs/main/uninstall.ps1)))
```

### Options

Pour tout retirer sans questions jusqu'à l'étape 4, ajouter `desinstaller --tout` à la fin de la commande macOS/Linux, ou `-Tout` à la fin de la commande Windows. Pour inclure aussi Homebrew ou Scoop, ajouter de plus `--avec-gestionnaire` ou `-AvecGestionnaire`.

> [!WARNING]
> Ne pas lancer la copie locale `~/.emacs.d/uninstall.sh` : le script supprime `.emacs.d` pendant qu'il s'exécute. Toujours passer par la commande ci-dessus.

## Modules

**Interface**

| Module                  | Rôle                                                            |
|-------------------------|-----------------------------------------------------------------|
| `metal-dashboard.el`    | Tableau de bord d'accueil, fichiers récents, signets            |
| `metal-apparence.el`    | Thème clair/sombre, espacements, onglets                        |
| `metal-toolbar.el`      | Primitives de barre d'outils en en-tête                           |
| `metal-icones.el`       | Rendu couleur des icônes, identique sur toutes les plateformes  |
| `metal-explorateur.el`  | Explorateur de fichiers (Treemacs)                              |
| `metal-dired.el`        | Dired dans le style du tableau de bord                          |
| `metal-buf-deplace.el`  | Déplacement de tampons entre fenêtres                           |
| `metal-capture.el`      | Capture PNG d'une fenêtre Emacs                                 |
| `metal-utile.el`        | Utilitaires partagés                                            |

**Langages et documents**

| Module                     | Rôle                                                         |
|----------------------------|--------------------------------------------------------------|
| `metal-python.el`          | Environnement Python, console IPython, gestion Conda           |
| `metal-prolog.el`          | Environnement SWI-Prolog avec pliage et traçage              |
| `metal-org.el`             | Org-mode étendu, glisser-déposer, synchronisation iCloud          |
| `metal-quarto.el`          | Mode Quarto, gestion TinyTeX                                 |
| `metal-quarto-barre.el`    | Barre d'outils Quarto (.qmd / .md)                           |
| `metal-quarto-reglages.el` | Panneau des réglages de mise en page                         |
| `metal-quarto-entete.el`   | Masquage des réglages techniques de l'en-tête                |
| `metal-pdf.el`             | Visualisation, annotation et impression de PDF               |
| `metal-pdf-serveur.el`     | Serveur epdfinfo : installation et accord des versions       |
| `metal-pdf-version.el`     | Version épinglée de pdf-tools (fichier généré)               |
| `metal-nettoyer.el`        | Nettoyage des caractères parasites et reformatage            |
| `metal-calendrier.el`      | Calendrier calfw avec import ICS                             |

**Agents IA**

| Module                                 | Rôle                                                  |
|----------------------------------------|-------------------------------------------------------|
| `metal-agent.el`                       | Dialogue avec l'agent depuis la barre d'outils        |
| `metal-agent-profils.el`               | Profils d'agent par mode (défaut + personnels)        |
| `metal-agent-permissions.el`           | Permissions de lecture des agents                     |
| `metal-agents-catalogue-externe.el`    | Catalogue des agents (Claude, ChatGPT, Antigravity)   |
| `metal-agents-formulaire.el`           | Formulaire d'ajout d'un agent                         |
| `metal-agents-formulaire-detection.el` | Détection assistée des arguments d'un agent          |
| `metal-revision.el`                    | Révision Ediff, bloc par bloc                         |
| `metal-comparer.el`                    | Comparaison de deux documents                         |
| `metal-prompt.el`                      | Prompt structuré lié à un programme Prolog            |
| `metal-algo.el`                        | Algorithme en Org transformé en programme Python      |
| `metal-secretaire.el`                  | Transcription d'assemblées (API Gladia, optionnel)    |

**Système**

| Module                  | Rôle                                                            |
|-------------------------|-----------------------------------------------------------------|
| `metal-deps.el`         | Assistant d'installation des dépendances et des agents IA       |
| `metal-git.el`          | Mise à jour depuis GitHub (`M-x metal-mise-a-jour-github`)      |
| `metal-distribution.el` | Préparation d'une archive ZIP de distribution                   |
| `metal-securite.el`     | Corbeille interne avec restauration                             |

## Signalement de problèmes

Pour les bugs ou suggestions, ouvrir une [issue](https://github.com/JacquesLadouceur/metalemacs/issues).

## Licence

Copyright © 2023–2026 Jacques Ladouceur — distribué sous licence GPL v3.

## Auteur

**Jacques Ladouceur**
[jacques.ladouceur@gmail.com](mailto:jacques.ladouceur@gmail.com)
