# Legacy packages remove the live directory from their old postrm, after
# dpkg unpacks the replacement. dpkg follows an existing directory symlink.
# Point it at a clean staging directory until the old removal has run.
live=/usr/share/webmin/$plugin
state=/usr/share/.webmin-$plugin-upgrade

begin_plugin_upgrade() {
    if [ ! -d "$state/new" ]; then
        # If configure reached the move already, there is nothing to redirect.
        [ ! -d "$state" ] || return 0
        if ! dpkg-query -L "$DPKG_MAINTSCRIPT_PACKAGE" 2>/dev/null |
            grep -Fxq -- "$archive"; then
            return 0
        fi
        mkdir -m 0700 -- "$state"
        mkdir -m 0755 -- "$state/new"
        if [ -e "$live" ] || [ -L "$live" ]; then
            mv -T -- "$live" "$state/old"
        fi
    fi

    if [ "$(readlink -- "$live")" != "$state/new" ]; then
        ln -sT -- "$state/new" "$live"
    fi
}

finish_plugin_upgrade() {
    if [ -d "$state/new" ]; then
        if [ "$(readlink -- "$live")" = "$state/new" ]; then
            unlink -- "$live"
        fi
        [ ! -e "$live" ]
        [ ! -L "$live" ]
        mv -T -- "$state/new" "$live"
    fi
}

abort_plugin_upgrade() {
    [ -d "$state" ] || return 0
    if [ "$(readlink -- "$live")" = "$state/new" ]; then
        unlink -- "$live"
    fi
    if [ -e "$state/old" ] || [ -L "$state/old" ]; then
        mv -T -- "$state/old" "$live"
    fi
    rm -rf -- "$state"
}
