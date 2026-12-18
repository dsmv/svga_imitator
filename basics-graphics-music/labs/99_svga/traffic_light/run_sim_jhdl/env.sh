
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
FILE="../_env_user.sh"
DEFAULT=/tools/janushdl-0.29.0-linux-x86_64/bin

if [ -f "$FILE" ]; then
    echo "$FILE exists, use it"
    source "$FILE"
else
    echo "$FILE missing, use default"
    echo "  $DEFAULT"
    export PATH="$DEFAULT:$PATH"
fi
