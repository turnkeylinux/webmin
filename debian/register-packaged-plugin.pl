#!/usr/bin/perl
use strict;
use warnings;
use Cwd qw(abs_path);
use Getopt::Long qw(GetOptions);
BEGIN { $ENV{'WEBMIN_CONFIG'} = '/etc/webmin'; }
use WebminCore;

my ($preserve_grants, $inherit_from);
GetOptions(
    'preserve-grants' => \$preserve_grants,
    'inherit-from=s' => \$inherit_from,
) or die "Invalid plugin configuration options\n";
@ARGV == 1 && $ARGV[0] =~ /\A[a-z0-9][a-z0-9-]*\z/
    or die "Expected one installed plugin name\n";
my ($plugin) = @ARGV;

our ($root_directory, $config_directory, $module_config_directory, %gconfig, $no_acl_check);
$0 = abs_path($0) or die "Could not resolve the Webmin registration script\n";
$no_acl_check++;
init_config();
my $runtime_dir = module_root_directory($plugin);
my $is_module = -r "$runtime_dir/module.info";
$is_module || -r "$runtime_dir/theme.info"
    or die "Webmin plugin $plugin is missing\n";

foreign_require('webmin', 'webmin-lib.pl');
if ($is_module && !$preserve_grants) {
    my $users = webmin::get_newmodule_users() // ['root', 'admin'];
    if (defined $inherit_from) {
        # The split certificate and security modules retain their parent's
        # privilege boundary, including access granted through Webmin groups.
        my %acl;
        read_acl(undef, \%acl);
        foreign_require('acl', 'acl-lib.pl');
        $users = [
            (grep { indexof($inherit_from, @{$acl{$_}}) >= 0 } keys %acl),
            (map { $_->{'name'} }
             grep { indexof($inherit_from, @{$_->{'modules'}}) >= 0 } acl::list_groups()),
        ];
    }
    webmin::grant_user_module($users, [$plugin]);
}

my $config = "$config_directory/$plugin";
my $new_config = !-d $config;
my $perl = get_perl_path();
system(
    $perl, "$root_directory/copyconfig.pl",
    "$gconfig{'os_type'}/$gconfig{'real_os_type'}",
    "$gconfig{'os_version'}/$gconfig{'real_os_version'}",
    $root_directory, $config_directory, $plugin,
) == 0 or die "Could not configure Webmin plugin $plugin\n";

if ($is_module && $new_config && supports_users()) {
    my @mode = stat($module_config_directory);
    if (@mode) {
        system('chown', '-R', "$mode[4]:$mode[5]", $config) == 0
            or die "Could not set ownership of $config\n";
        system('chmod', '-R', sprintf('%o', $mode[2] & 0777), $config) == 0
            or die "Could not set permissions on $config\n";
    }
}

flush_webmin_caches();
if (-r "$runtime_dir/postinstall.pl") {
    # Match the upstream archive installer: optional hooks may be absent
    # on the detected OS even though the package's files are installed.
    eval {
        local $main::error_must_die = 1;
        foreign_require($plugin, 'postinstall.pl');
        foreign_call($plugin, 'module_install');
    };
}
