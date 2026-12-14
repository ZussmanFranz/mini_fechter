#!/bin/sh
set -eu

usage() {
    echo "Usage: $0 <input.mmd> -o <output.png>"
}

INPUT=""
OUTPUT=""

while [ "$#" -gt 0 ]; do
    case "$1" in
        -o|--output)
            if [ "$#" -lt 2 ]; then
                echo "Error: missing output path after $1" >&2
                usage >&2
                exit 1
            fi
            OUTPUT="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Error: unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
        *)
            if [ -z "$INPUT" ]; then
                INPUT="$1"
            else
                echo "Error: unexpected argument '$1'" >&2
                usage >&2
                exit 1
            fi
            shift
            ;;
    esac
done

if [ -z "$INPUT" ] || [ -z "$OUTPUT" ]; then
    usage >&2
    exit 1
fi

if [ ! -f "$INPUT" ]; then
    echo "Error: input file not found: $INPUT" >&2
    exit 1
fi

mkdir -p "$(dirname "$OUTPUT")"

if command -v mmdc >/dev/null 2>&1; then
    mmdc -i "$INPUT" -o "$OUTPUT" -t default -b white -s 3
else
    npx -y @mermaid-js/mermaid-cli -i "$INPUT" -o "$OUTPUT" -t default -b white -s 3
fi