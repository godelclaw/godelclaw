# The same project has one default session across launchers and symlinks.
# A caller can always choose a different session with --state-dir.
project_state() {
    local digest
    digest=$(printf %s "$1" | sha256sum)
    printf '%s/godelclaw/projects/%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}" "${digest:0:32}"
}

# A project session keeps its own writable memory, configuration, and logs.
# The executable files stay in the installation. Never copy agent history.
project_home() {
    local app=$1 target=$2 item
    mkdir -p -- "$target/config"
    (
        cd -- "$app"
        # Relative imports follow symlinks. Keep the two small entry
        # files beside this session's generated config/channel.metta.
        for item in cetta_bootstrap.metta lib_mettaclaw.metta; do
            if [ -L "$target/$item" ] || ! cmp -s "$item" "$target/$item"; then
                install -m 644 "$item" "$target/.$item.$$"
                mv -fT "$target/.$item.$$" "$target/$item"
            fi
        done
        for item in run.metta cetta_run.metta lib_nal*.metta coding_*.metta work_delivery_main.metta \
                    src scripts channels modes identity run.sh initialize.sh CETTA_REF \
                    config/{default.toml,secrets.env.example,environment_fields.metta,unicode-casefold-15.metta}; do
            if [[ ! -e $target/$item || ( -L $target/$item && ! $app/$item -ef $target/$item ) ]]; then
                ln -sfnT -- "$app/$item" "$target/$item"
            fi
        done
    )
}
