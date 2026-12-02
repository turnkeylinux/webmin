#!/bin/bash
set -e
#
# Stage each plugin in its own Debian package and generate maintainer scripts.

if [[ "$DH_VERBOSE" -ne 0 ]]; then
    set -x
fi

PROGNAME=webmin
BUILDROOT="debian/$PROGNAME"
TIMESTAMP="2025-01-01 00:00:00Z"

for plugin in modules/* themes/*; do
    plugin_name=$(basename "$plugin")
    plugin_type=${plugin%%/*}
    legacy_archive="/usr/share/webmin/${plugin_type%s}-archives/$plugin_name.wb${plugin_type:0:1}.gz"
    plugin_path="$BUILDROOT-$plugin_name/usr/share/webmin/$plugin_name"
    mkdir -p "$plugin_path"
    cp -a "$plugin/." "$plugin_path/"
    if [[ "$plugin_name" == authentic-theme ]]; then
        for product in cloudmin webmin virtualmin; do
            manifest="manifest-$product.json"
            ln -sT "/etc/webmin/authentic-theme/$manifest" "$plugin_path/$manifest"
        done
    fi
    chmod -R o-w "$plugin_path"
    find "$plugin_path" -type f \( -name '*.cgi' -o -name '*.pl' \) -print0 |
        xargs -0r perl webmin_core/perlpath.pl /usr/bin/perl
    find "$plugin_path" -exec touch --no-dereference -d "$TIMESTAMP" -- {} +

    maint_script="debian/$PROGNAME-$plugin_name"
    for step in preinst postinst postrm; do
        {
            printf '#!/bin/sh\nset -e\nplugin=%s\narchive=%s\n' "$plugin_name" "$legacy_archive"
            cat debian/plugin-migration.sh
            case "$step" in
                preinst)
                    cat <<'SCRIPT'

if [ "$1" = upgrade ]; then
    begin_plugin_upgrade
fi
SCRIPT
                    ;;
                postinst)
                    cat <<'SCRIPT'

if [ "$1" = configure ]; then
    finish_plugin_upgrade
    cd /usr/share/webmin
    export PERL5LIB=/usr/share/webmin
    if [ -n "${2:-}" ]; then
        ./register-packaged-plugin.pl --preserve-grants "$plugin"
    else
        ./register-packaged-plugin.pl "$plugin"
    fi
    if [ -d "$state" ]; then
        rm -rf -- "$state"
    fi
fi
SCRIPT
                    ;;
                postrm)
                    cat <<'SCRIPT'

case "$1" in
    abort-upgrade|abort-install) abort_plugin_upgrade ;;
    remove|purge)
        if [ "$(readlink -- "$live")" = "$state/new" ]; then
            unlink -- "$live"
        fi
        if [ -d "$state" ]; then
            rm -rf -- "$state"
        fi
        ;;
esac
SCRIPT
                    ;;
            esac
            printf '\n#DEBHELPER#\n'
        } > "$maint_script.$step"
        if [[ "$step" == postinst && -e "debian/postinst.d/$plugin_name" ]]; then
            cat "debian/postinst.d/$plugin_name" >> "$maint_script.$step"
        fi
        touch -d "$TIMESTAMP" "$maint_script.$step"
    done
done
