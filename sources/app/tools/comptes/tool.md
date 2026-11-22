# Tool 01 — Gestion de comptes (cahier des charges)

Ce document décrit **ce que les programmes doivent faire**, pas comment les écrire.
Il ne contient volontairement aucun code COBOL.

## 1. Objet

Une petite chaîne de traitement par lots, comme on en trouve dans la plupart des
applications de gestion en COBOL :

1. on dispose d'un fichier de comptes et d'un fichier de mouvements du jour ;
2. on contrôle les mouvements ;
3. on les trie ;
4. on les applique aux comptes ;
5. on édite un relevé.

Chaque étape est un **lot** : un programme indépendant, livrable et testable seul.
Fais-les dans l'ordre, chaque lot réutilise ce que le précédent a produit.

## 2. Organisation dans le dépôt

Dossier du tool : `sources/app/tools/01_comptes/`

| Élément | Emplacement |
|---|---|
| Ce document | `tools/01_comptes/tool.md` |
| Programmes | `tools/01_comptes/<nom>.cob` (un par lot) |
| Fichiers d'entrée | `tools/01_comptes/data/` |
| Fichiers produits | `tools/01_comptes/out/` |

Lancement d'un lot : `just tool-run 01 <nom>` (par exemple `just tool-run 01 lstcpt`).

Deux choses à savoir sur l'environnement :

- les tools sont compilés en **format fixe** (colonnes 7 à 72) ;
- le programme s'exécute depuis `sources/app` : les chemins de fichiers relatifs
  partent de là, pas du dossier du tool.

## 3. Exigences communes à tous les lots

- **E1** — Le résultat de chaque ouverture, lecture et écriture de fichier est vérifié.
- **E2** — Si un fichier d'entrée est absent ou illisible : message clair indiquant
  le fichier concerné, puis arrêt propre.
- **E3** — Code retour du programme :
  - `0` : traitement terminé sans anomalie ;
  - `4` : traitement terminé, mais des rejets ou anomalies ont été signalés ;
  - `12` : traitement interrompu (erreur de fichier).

  Avec un code différent de 0, `just` affiche « Recipe failed » : c'est normal.
- **E4** — Chaque programme affiche en fin de traitement un compte rendu
  (nombre d'enregistrements lus, écrits, rejetés…).
- **E5** — Les montants sont calculés en décimal exact, avec signe, sans perte de centimes.
- **E6** — Aucun fichier n'est chargé entièrement en mémoire : on suppose que les
  fichiers réels contiennent des millions de lignes.

## 4. Description des fichiers

Tous les fichiers sont des fichiers texte, un enregistrement par ligne, à zones de
largeur fixe, sans séparateur. Les espaces de fin de ligne peuvent être absents.

### 4.1 Comptes — `comptes.dat` (37 caractères)

Trié par numéro de compte croissant, un seul enregistrement par compte.

| Zone | Position | Longueur | Contenu |
|---|---|---|---|
| Numéro de compte | 1–6 | 6 | chiffres |
| Nom du titulaire | 7–26 | 20 | texte cadré à gauche |
| Signe du solde | 27 | 1 | `+` ou `-` |
| Solde | 28–36 | 9 | chiffres, les 2 derniers sont les centimes, pas de virgule |
| Statut | 37 | 1 | `O` = ouvert, `F` = fermé |

Exemple : `+000150000` représente un solde de +1500,00.

### 4.2 Mouvements — `mouvements.dat` (42 caractères)

Non trié, peut contenir des lignes erronées.

| Zone | Position | Longueur | Contenu |
|---|---|---|---|
| Numéro de compte | 1–6 | 6 | chiffres |
| Date | 7–14 | 8 | AAAAMMJJ |
| Type | 15 | 1 | `D` = débit, `C` = crédit |
| Montant | 16–22 | 7 | chiffres, les 2 derniers sont les centimes, toujours positif |
| Libellé | 23–42 | 20 | texte cadré à gauche |

### 4.3 Fichiers produits

| Fichier | Produit par | Format |
|---|---|---|
| `mouvements.ok` | lot 2 | identique à `mouvements.dat` |
| `mouvements.rej` | lot 2 | mouvement (42) + code motif (1 chiffre) |
| `mouvements.tri` | lot 3 | identique à `mouvements.dat` |
| `comptes.new` | lot 4 | identique à `comptes.dat` |
| `mouvements.app` | lot 4 | identique à `mouvements.dat` |
| `anomalies.dat` | lot 4 | mouvement (42) + code anomalie (1 lettre) |
| `releve.lst` | lot 5 | état imprimable, voir lot 5 |

## 5. Les lots

### Lot 1 — `lstcpt` : lister les comptes

**Entrée :** `comptes.dat`

**Traitement :** afficher à l'écran une ligne par compte, puis un total.

- Chaque ligne montre le numéro, le nom, le solde et le statut.
- Le solde est affiché de façon lisible : virgule décimale, zéros de gauche
  supprimés, signe `-` visible pour un solde négatif (`1500,00`, `-120,00`, `0,00`).
- Le statut est affiché en clair : `OUVERT` ou `FERME`.
- En fin de liste : nombre de comptes lus et total des soldes.

**Recette (avec le jeu d'essai) :** 5 comptes lus, total des soldes = 4405,50.
Renomme temporairement `comptes.dat` : le programme doit s'arrêter avec un message
et le code retour 12.

### Lot 2 — `ctlmvt` : contrôler les mouvements

**Entrée :** `mouvements.dat`
**Sorties :** `mouvements.ok`, `mouvements.rej`

**Traitement :** chaque mouvement est contrôlé. S'il est correct, il est recopié tel
quel dans `mouvements.ok`. Sinon il est recopié dans `mouvements.rej`, suivi du code
du motif de rejet.

Contrôles, appliqués dans cet ordre ; on retient le **premier** motif rencontré :

| Code | Motif |
|---|---|
| 1 | Numéro de compte non numérique |
| 2 | Date invalide : non numérique, mois hors 01–12, ou jour impossible pour ce mois (années bissextiles comprises) |
| 3 | Type différent de `D` et `C` |
| 4 | Montant non numérique ou égal à zéro |

Ce lot ne vérifie pas que le compte existe : c'est le rôle du lot 4.

**Compte rendu :** mouvements lus, acceptés, rejetés, et nombre de rejets par motif.

**Recette :** 15 lus, 10 acceptés, 5 rejetés (motif 1 : 1, motif 2 : 2, motif 3 : 1,
motif 4 : 1). Code retour 4.

Cas à ajouter toi-même au jeu d'essai : `20240229` (valide) et `20260229` (invalide).

### Lot 3 — `trimvt` : trier les mouvements

**Entrée :** `mouvements.ok`
**Sortie :** `mouvements.tri`

**Traitement :** trier par numéro de compte croissant, puis par date croissante.
Deux mouvements du même compte à la même date restent dans leur ordre d'origine.

**Recette :** 10 mouvements en sortie. Pour le compte 000101, l'ordre des libellés
est LOYER, COURSES, REMBOURSEMENT.

### Lot 4 — `majcpt` : mettre à jour les comptes

**Entrées :** `comptes.dat`, `mouvements.tri`
**Sorties :** `comptes.new`, `mouvements.app`, `anomalies.dat`

**Traitement :** appliquer les mouvements aux comptes, dans l'ordre du fichier trié.

- Un crédit augmente le solde, un débit le diminue.
- `comptes.new` contient **tous** les comptes, dans le même ordre, avec leur nouveau
  solde (inchangé s'il n'y a eu aucun mouvement appliqué).
- Chaque mouvement appliqué est recopié dans `mouvements.app`.
- Chaque mouvement non appliqué est recopié dans `anomalies.dat`, suivi du code
  d'anomalie.

Anomalies, vérifiées dans cet ordre :

| Code | Anomalie |
|---|---|
| `I` | Le compte n'existe pas |
| `F` | Le compte est fermé (débit comme crédit) |
| `D` | Découvert dépassé : débit qui ferait passer le solde sous −500,00 |

Un débit qui amène le solde exactement à −500,00 est accepté.
Un mouvement refusé ne modifie pas le solde ; les mouvements suivants du même compte
sont traités normalement.

**Contrainte :** chaque fichier d'entrée est lu une seule fois, du début à la fin
(voir E6).

**Compte rendu :** comptes lus, mouvements lus, appliqués, en anomalie (par code).

**Recette :** 7 mouvements appliqués, 3 anomalies (une de chaque code). Code retour 4.

| Compte | Ancien solde | Nouveau solde |
|---|---|---|
| 000101 | 1500,00 | 854,50 |
| 000205 | 25,50 | 1225,50 |
| 000310 | −120,00 | −170,00 |
| 000420 | 3000,00 | 3000,00 |
| 000512 | 0,00 | 75,25 |

Total des nouveaux soldes : 4985,25.

### Lot 5 — `edtrel` : éditer le relevé

**Entrées :** `comptes.dat`, `mouvements.app`
**Sortie :** `releve.lst`

**Traitement :** produire un relevé lisible, compte par compte.

Pour chaque compte :

- un en-tête avec le numéro et le nom du titulaire ;
- l'ancien solde ;
- une ligne par mouvement : date au format JJ/MM/AAAA, libellé, montant placé dans
  une colonne « Débit » ou une colonne « Crédit » ;
- le total des débits, le total des crédits, le nouveau solde ;
- un compte sans mouvement apparaît quand même, avec la mention `AUCUN MOUVEMENT`.

En fin de relevé : nombre de comptes, total général des débits, total général des
crédits.

Les montants sont alignés à droite, avec virgule décimale et sans zéros de gauche.
La mise en page exacte est libre, tant que les colonnes sont alignées.

**Recette :**

| Compte | Débits | Crédits | Nouveau solde |
|---|---|---|---|
| 000101 | 845,50 | 200,00 | 854,50 |
| 000205 | 0,00 | 1200,00 | 1225,50 |
| 000310 | 300,00 | 250,00 | −170,00 |
| 000420 | aucun mouvement | | 3000,00 |
| 000512 | 0,00 | 75,25 | 75,25 |

Totaux généraux : débits 1145,50, crédits 1725,25.
Les nouveaux soldes doivent être identiques à ceux de `comptes.new`.

## 6. Jeu d'essai

À copier tel quel dans `tools/01_comptes/data/`.

`comptes.dat`

```
000101DUPONT MARIE        +000150000O
000205MARTIN PAUL         +000002550O
000310BERNARD LUCIE       -000012000O
000420PETIT JEAN          +000300000F
000512ROBERT ANNE         +000000000O
```

`mouvements.dat`

```
00020520261102C0120000SALAIRE
00010120261103D0004550COURSES
00031020261103D0030000LOYER
00010120261101D0080000LOYER
00A10120261104C0001000VIREMENT
00020520261331D0002000RETRAIT
00031020261105X00A5000DIVERS
00051220261105D0000000FRAIS
00031020261104D0010000ELECTRICITE
00042020261106C0050000REMBOURSEMENT
00099920261106C0010000VIREMENT
00010120261103C0020000REMBOURSEMENT
00051220261107C0007525VIREMENT
00020520260230D0001500RETRAIT
00031020261106C0025000SALAIRE
```

## 7. Évolutions possibles (après le lot 5)

À ne commencer qu'une fois la chaîne complète et recettée :

- partager les descriptions d'enregistrements entre les programmes au lieu de les
  recopier ;
- sortir le contrôle de date dans un sous-programme appelé par les autres ;
- remplacer `comptes.dat` par un fichier à accès direct par numéro de compte ;
- ajouter une recette `just` qui enchaîne les cinq lots et s'arrête si un code
  retour vaut 12.
