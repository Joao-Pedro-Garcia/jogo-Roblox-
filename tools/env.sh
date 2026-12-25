# Ferramentas compiladas nesta máquina. Em outra máquina, instale rojo/lune/stylua/selene/luau-lsp e ajuste o PATH.
export PATH="$PATH:/opt/rbxtools/bin"
export GLOBAL_TYPES="${GLOBAL_TYPES:-/opt/rbxtools/globalTypes.d.luau}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
