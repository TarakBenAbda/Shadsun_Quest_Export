#!/bin/sh
# Shadsun Quest Export — tests/check_globals.sh
# Auteur : Tarak Ben Abda – novembre 2026
# FR : Syntaxe de chaque fichier et globales écrites ; échoue hors liste blanche.
# EN : Syntax of each file and written globals; fails outside the allow list.
ADDON="${1:-$(dirname "$0")/../../ShadsunQuestExport}"
ALLOW="SLASH_SHADSUNQUESTEXPORT1 ShadsunQuestExportCharacter ShadsunQuestExportTurnIns ShadsunQuestExportSettings ShadsunQuestExportLibrary ShadsunQuestExport_RouteNext ShadsunQuestExport_RoutePrev ShadsunQuestExport_RouteWindow BINDING_HEADER_SHADSUNQE BINDING_NAME_SHADSUNQE_NEXT BINDING_NAME_SHADSUNQE_PREV BINDING_NAME_SHADSUNQE_WINDOW"
STATUS=0
for f in $(find "$ADDON" -name "*.lua" | sort); do
  luac5.1 -p "$f" || STATUS=1
  for g in $(luac5.1 -l -p "$f" | grep SETGLOBAL | sed -E 's/.*; (.*)$/\1/' | sort -u); do
    case " $ALLOW " in *" $g "*) ;; *) echo "GLOBALE ÉCRITE INCONNUE : $g dans $f"; STATUS=1 ;; esac
  done
done
[ $STATUS -eq 0 ] && echo "Résultat : syntaxe valide, aucune globale écrite hors liste."
exit $STATUS
