# Legacy packages remove the live directory from their old postrm, after
# dpkg unpacks the replacement. dpkg follows an existing directory symlink.
# Point it at a clean staging directory until the old removal has run.
live=/usr/share/webmin/$plugin
state=/usr/share/.webmin-$plugin-upgrade

begin_plugin_upgrade() {
    if dpkg-query -L "$DPKG_MAINTSCRIPT_PACKAGE" 2>/dev/null |
        grep -Fxq -- "$archive"; then
        # Either mkdir may have completed before an interrupted unpack.
        # The old package still owns the archive until dpkg replaces it.
        mkdir -p -m 0700 -- "$state"
        mkdir -p -m 0755 -- "$state/new"
        if [ "$(readlink -- "$live")" != "$state/new" ] &&
            { [ -e "$live" ] || [ -L "$live" ]; }; then
            [ ! -e "$state/old" ]
            [ ! -L "$state/old" ]
            mv -T -- "$live" "$state/old"
        fi
    fi

    if [ -d "$state/new" ] && [ "$(readlink -- "$live")" != "$state/new" ]; then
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
