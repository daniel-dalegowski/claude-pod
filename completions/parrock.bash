# Bash completion for parrock. Options can be typed without their dashes: 'd<Tab>' gives --down.
_parrock() {
    local cur=${COMP_WORDS[COMP_CWORD]} prev=${COMP_WORDS[COMP_CWORD-1]} word opt i
    COMPREPLY=()
    # After '--' comes a command for the container.
    for ((i = 1; i < COMP_CWORD; i++)); do
        [[ ${COMP_WORDS[i]} == -- ]] && { compopt -o default; return; }
    done
    if [[ $prev == --path ]]; then
        compopt -o filenames
        mapfile -t COMPREPLY < <(compgen -d -- "$cur")
        return
    fi

    local opts="--path --docker --down --stop --list --prune --rebuild --fix-dns --version --help"
    [[ " ${COMP_WORDS[*]} " == *" --rebuild "* ]] && opts="--no-cache"
    word=${cur#"${cur%%[!-]*}"}
    for opt in $opts; do
        # 'd' and 'do' mean --down; --docker, the unsafe one, takes 'doc'.
        [[ $opt == --docker && ($word == d || $word == do) ]] && continue
        [[ ${opt#--} == "$word"* ]] && COMPREPLY+=("$opt")
    done

    # Otherwise it is the project directory. './d<Tab>' reaches a directory named like an option.
    if ((${#COMPREPLY[@]} == 0)) && [[ $cur != -* ]]; then
        compopt -o filenames
        mapfile -t COMPREPLY < <(compgen -d -- "$cur")
    fi
}
complete -F _parrock parrock
