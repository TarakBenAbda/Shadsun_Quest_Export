# Import de fichiers de guides protégés — architecture et état

Created by Tarak Ben Abda – décembre 2026 · [English](PROTECTED-FILE-IMPORT.md)

## État actuel (à lire d'abord)

- Le moteur 2.0 lit **uniquement** le pack natif `#SQE-GUIDE-PACK v1`. Il ne sait pas comment un pack a été préparé.
- La conversion d'autres formats se fait **hors du jeu**, avec l'outil local `tools/import_pack.py`.
- Profils livrés : `native` (pack natif), `sqe-route-v1` (itinéraires `#SQE-ITINERAIRE v1` / `#SQE-ROUTE v1`) et `synthetic-protected-v1`, **un profil fictif de test**.
- **Aucune compatibilité avec un fichier protégé réel n'est revendiquée.** Elle ne le sera qu'après la recette décrite plus bas, avec le fichier, la clé et la spécification du profil fournis par leur propriétaire.
- Aucun fichier réel, aucune clé, aucun contenu de production ne figure dans le dépôt ni dans le zip.

## Registre d'adaptateurs

Chaque profil est une classe de `tools/import_pack.py` avec :

| Fonction | Rôle |
|---|---|
| `detect(octets)` | reconnaît son en-tête ; jamais d'après l'extension du fichier |
| `read(octets, clé, limites)` | lit et vérifie l'enveloppe, applique la protection du profil, vérifie l'intégrité **avant** de déchiffrer, borne la décompression ; ne fait jamais qu'interpréter des données |
| `normalize(intermédiaire, métadonnées)` | convertit vers le pack natif en conservant ordre, identifiants, logique, métadonnées et extensions non comprises ; rapport de couverture |
| `validate(pack)` | mêmes règles que l'add-on (`sqe_pack.validate`) |
| `write(pack, dossier)` | écrit `.sqe.json`, le texte à coller, les fragments et le rapport ; n'écrase jamais la source |

Limites par défaut : 64 Mio en entrée, 64 Mio après décompression, itérations de dérivation de clé bornées. Toute erreur (format inconnu, profil différent de celui demandé, mauvaise clé, données altérées, décompression excessive, instruction non prise en charge) produit un diagnostic précis et **aucun fichier**.

## La clé

- Saisie **masquée** (`getpass`) uniquement.
- Jamais en argument de commande, en variable d'environnement, dans un fichier de configuration, un journal, la sortie, les SavedVariables ou l'export IA. Un test vérifie qu'elle n'apparaît dans aucun fichier produit.
- L'add-on ne reçoit que le pack natif résultant.

## Utilisation

```
python3 tools/import_pack.py --list-profiles
python3 tools/import_pack.py mon_fichier.txt --out sortie
python3 tools/import_pack.py mon_fichier.txt --out sortie --profile synthetic-protected-v1
```

L'outil demande la clé si le profil en a besoin, puis écrit dans `sortie/` le pack natif et le texte à coller (ou les fragments). Dans le jeu : Guides > Importer.

## Profil fictif `synthetic-protected-v1`

Il sert à tester la chaîne complète sans contenu réel. Il n'imite aucun format existant.

```
#SQE-SYNTHETIC-PROTECTED v1
kdf=pbkdf2-sha256;iter=<n>;salt=<base64>;nonce=<base64>;tag=<base64>
<données base64 sur plusieurs lignes>
#END
```

- Dérivation : PBKDF2-HMAC-SHA256 (clé, sel, n itérations) → 64 octets : 32 pour le chiffrement, 32 pour l'authentification.
- Authentification : HMAC-SHA256 sur les paramètres et les données chiffrées, vérifiée avant tout déchiffrement (comparaison à temps constant).
- Chiffrement de test : flux HMAC-SHA256(clé, nonce ‖ compteur) combiné par OU exclusif ; contenu : pack natif compressé (zlib), décompression bornée.
- Ce profil est un banc d'essai, **pas une garantie de sécurité moderne**. Un futur format protégé natif devra utiliser un chiffrement authentifié standard.

## Recette ultérieure (avant toute revendication)

1. Le propriétaire fournit localement le fichier, la clé et la spécification exacte du profil : structure de l'enveloppe, version, encodage, traitement de la clé, protection, compression, intégrité, format du contenu.
2. Ajouter un adaptateur indépendant (bibliothèques compatibles avec la licence GPL v3 du projet, mentions légales conservées).
3. Comparer : nombre de guides et d'étapes, empreintes, références, conditions, localisation ; tester mauvaise clé, altération, gros fichier, import complet, rechargement et navigation.
4. Le fichier et la clé ne sont jamais ajoutés au dépôt.
5. Le moteur de l'add-on n'a pas à changer si le modèle natif couvre les données ; sinon, la nouvelle donnée passe par le registre (`registryVersion`).

Option non retenue pour 2.0 : un adaptateur Lua dans l'add-on qui accepterait directement un texte protégé et sa clé. La clé transiterait par la fenêtre du jeu et le déchiffrement d'un gros fichier y serait lent ; l'outil local reste la voie prévue.
