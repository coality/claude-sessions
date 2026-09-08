#!/usr/bin/env bash
# tests/run.sh — suite de tests bout-en-bout pour claude-sessions.
#
# Tout est isolé : session tmux jetable, configuration temporaire, faux binaire
# « claude », faux ~/.claude.json. Le parc réel et la vraie config ne sont jamais
# touchés. Usage :  ./tests/run.sh   (sortie 0 = tout passe)
set -uo pipefail   # pas de -e : un test qui échoue ne doit pas arrêter la suite

HERE="$(cd "$(dirname "$0")" && pwd -P)"
CS="$HERE/../claude-sessions"
TMP="$(mktemp -d)"

export CLAUDE_SESSIONS_CONFIG="$TMP/config.json"
export CLAUDE_TMUX_SESSION="cs-test-$$"
export CLAUDE_JSON="$TMP/claude.json"
export CLAUDE_CONFIG_DIR="$TMP/claude-config"
export CLAUDE_BIN="$TMP/fake-claude"
export CLAUDE_GRACE_TIMEOUT=6
export CLAUDE_SETTLE_SECONDS=2

# Garde-fou : jamais sur la vraie session ni la vraie config.
case "$CLAUDE_TMUX_SESSION" in claude) echo "REFUS : session réelle." >&2; exit 2 ;; esac
case "$CLAUDE_JSON" in "$HOME/.claude.json") echo "REFUS : ~/.claude.json réel." >&2; exit 2 ;; esac

# Faux Claude Code : journalise ses arguments puis dort (il occupe le pane comme
# le ferait la vraie TUI, et meurt sur Ctrl-C / SIGTERM).
cat > "$CLAUDE_BIN" <<FAKE
#!/usr/bin/env bash
echo "\$*" >> "$TMP/launch.log"
exec sleep 3600
FAKE
chmod +x "$CLAUDE_BIN"
: > "$TMP/launch.log"

mkdir -p "$TMP/p1" "$TMP/p2" "$TMP/p3"

PASS=0; FAIL=0; CURRENT=""
t()  { CURRENT="$1"; }
ok()   { PASS=$((PASS+1)); printf '  \033[32m✓\033[0m %s\n' "$CURRENT${1:+ — $1}"; }
ko()   { FAIL=$((FAIL+1)); printf '  \033[31m✗\033[0m %s\n     %s\n' "$CURRENT" "$1"; }
is()      { if [ "$1" = "$2" ]; then ok; else ko "attendu « $2 », obtenu « $1 »"; fi; }
has()     { case "$1" in *"$2"*) ok ;; *) ko "« $2 » absent de : $(printf '%s' "$1" | head -3 | tr '\n' ' ')" ;; esac; }
hasnt()   { case "$1" in *"$2"*) ko "« $2 » ne devrait PAS être là" ;; *) ok ;; esac; }
cs()      { "$CS" "$@" 2>&1; }
windows() { tmux list-windows -t "$CLAUDE_TMUX_SESSION" -F '#{window_name}' 2>/dev/null | tr '\n' ' '; }
startcmd(){ tmux list-panes -s -t "$CLAUDE_TMUX_SESSION" -F '#{window_name}|#{pane_start_command}' 2>/dev/null | grep "^$1|" || true; }
cfg()     { python3 -c 'import json,sys;print(json.dumps(json.load(open(sys.argv[1])),sort_keys=True))' "$CLAUDE_SESSIONS_CONFIG" 2>&1; }
trusted() { python3 -c '
import json,sys
try: p=json.load(open(sys.argv[1])).get("projects",{})
except Exception: p={}
print("yes" if (p.get(sys.argv[2]) or {}).get("hasTrustDialogAccepted") else "no")' "$CLAUDE_JSON" "$1"; }

cleanup() {
  tmux kill-session -t "$CLAUDE_TMUX_SESSION" 2>/dev/null
  pkill -f "$CLAUDE_BIN" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

echo "claude-sessions — tests (session jetable : $CLAUDE_TMUX_SESSION)"
echo

echo "Configuration"
t "help sort en 0 et liste les commandes"
out="$(cs help)"; is "$?" "0" >/dev/null; has "$out" "add-project"

t "doc décrit le piège du dialogue de confiance"
has "$(cs doc)" "Is this a project you trust"

t "config sans fichier propose --init"
has "$(cs config)" "config --init"

t "init sans projet configuré échoue proprement"
out="$(cs init -d)"; code=$?
if [ "$code" -ne 0 ]; then has "$out" "Aucun projet configuré"; else ko "code de sortie $code, attendu ≠ 0"; fi

t "config --init crée le fichier"
cs config --init >/dev/null; if [ -f "$CLAUDE_SESSIONS_CONFIG" ]; then ok; else ko "$CLAUDE_SESSIONS_CONFIG absent"; fi

echo
echo "add-project / remove-project (parc éteint)"
t "add-project inscrit le projet dans le JSON"
cs add-project p1 "$TMP/p1" >/dev/null; has "$(cfg)" '"name": "p1"' 

t "add-project pré-accorde la confiance"
is "$(trusted "$TMP/p1")" "yes"

t "nom déjà pris → refus"
out="$(cs add-project p1 "$TMP/p2")"; code=$?
if [ "$code" -ne 0 ]; then has "$out" "déjà pris"; else ko "aurait dû échouer"; fi

t "répertoire déjà suivi → refus"
out="$(cs add-project autre "$TMP/p1")"; code=$?
if [ "$code" -ne 0 ]; then has "$out" "déjà suivi"; else ko "aurait dû échouer"; fi

t "répertoire inexistant → refus"
out="$(cs add-project x /nexiste/vraiment/pas)"; code=$?
if [ "$code" -ne 0 ]; then has "$out" "introuvable"; else ko "aurait dû échouer"; fi

t "nom invalide → refus"
out="$(cs add-project "mon projet" "$TMP/p2")"; code=$?
if [ "$code" -ne 0 ]; then has "$out" "Nom invalide"; else ko "aurait dû échouer"; fi

t "remove-project d'un inconnu → refus"
out="$(cs remove-project nawak)"; code=$?
if [ "$code" -ne 0 ]; then has "$out" "inconnu"; else ko "aurait dû échouer"; fi

t "ls (parc éteint) liste les projets configurés"
cs add-project p2 "$TMP/p2" >/dev/null
has "$(cs ls)" "p2"

echo
echo "Cycle de vie du parc"
t "init lance une fenêtre par projet"
cs init -d >/dev/null; is "$(windows)" "p1 p2 "

t "les instances tournent"
has "$(cs ls)" "active"

t "chaque instance a réellement été exécutée"
is "$(wc -l < "$TMP/launch.log" | tr -d ' ')" "2"

t "la commande lancée contient --permission-mode auto et --rc <nom>"
has "$(startcmd p1)" "--permission-mode auto --rc p1"

t "la session est publiée sous le nom de la fenêtre, pas un nom dérivé du dossier"
has "$(startcmd p1)" "CLAUDE_CODE_SESSION_NAME=p1"

t "1er lancement : pas de --continue (aucun historique)"
hasnt "$(startcmd p1)" "--continue"

t "init sur un parc déjà en marche ne relance rien"
has "$(cs init -d)" "déjà existante"

t "add-project ouvre la fenêtre immédiatement"
cs add-project p3 "$TMP/p3" >/dev/null; is "$(windows)" "p1 p2 p3 "

t "remove-project ferme la fenêtre et retire de la config"
cs remove-project p2 >/dev/null; is "$(windows)" "p1 p3 "
t "remove-project : le projet a bien disparu du JSON"
hasnt "$(cfg)" '"p2"'

t "stop ferme la session"
cs stop >/dev/null; if tmux has-session -t "$CLAUDE_TMUX_SESSION" 2>/dev/null; then ko "session encore là"; else ok; fi

t "stop ne laisse aucun processus orphelin"
sleep 1; n="$(pgrep -fc "$CLAUDE_BIN" 2>/dev/null || true)"; is "${n:-0}" "0"

t "stop sur un parc déjà éteint reste silencieux et sort en 0"
out="$(cs stop)"; code=$?
if [ "$code" -eq 0 ]; then has "$out" "Aucune session"; else ko "code $code"; fi

echo
echo "Reprise de contexte et options"
t "reload relance le parc"
cs reload -d >/dev/null; is "$(windows)" "p1 p3 "

t "--continue est ajouté quand un historique existe"
slug="$(printf '%s' "$TMP/p1" | sed 's/[^a-zA-Z0-9]/-/g')"
mkdir -p "$CLAUDE_CONFIG_DIR/projects/$slug" && : > "$CLAUDE_CONFIG_DIR/projects/$slug/session.jsonl"
cs stop >/dev/null; cs init -d >/dev/null
has "$(startcmd p1)" "--continue"

t "-f/--fresh ignore l'historique"
cs stop >/dev/null; cs init -d -f >/dev/null
hasnt "$(startcmd p1)" "--continue"

t "claudeArgs et remoteControl sont respectés"
cs stop >/dev/null
python3 - <<'PY'
import json, os
p = os.environ["CLAUDE_SESSIONS_CONFIG"]
c = json.load(open(p))
c["claudeArgs"] = ["--permission-mode", "plan", "--verbose"]
c["remoteControl"] = False
json.dump(c, open(p, "w"), indent=2)
PY
cs init -d >/dev/null
out="$(startcmd p1)"; has "$out" "--permission-mode plan --verbose"
t "remoteControl:false retire --rc"
hasnt "$out" " --rc "

t "--no-trust n'écrit aucun flag de confiance"
cs stop >/dev/null 2>&1; rm -f "$CLAUDE_JSON"
cs init -d --no-trust >/dev/null 2>&1
is "$(trusted "$TMP/p1")" "no"

t "…et prévient au lieu de laisser l'instance figée sans explication"
cs stop >/dev/null 2>&1; rm -f "$CLAUDE_JSON"
has "$(cs init -d --no-trust)" "Dialogue de confiance à valider"
cs stop >/dev/null 2>&1

echo
if [ "$FAIL" -eq 0 ]; then
  printf '\033[32m%d test(s) OK\033[0m\n' "$PASS"; exit 0
else
  printf '\033[31m%d échec(s)\033[0m sur %d tests\n' "$FAIL" "$((PASS+FAIL))"; exit 1
fi
