use strict;
require DynaLoader;
my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
my $sym = DynaLoader::dl_find_symbol($lib, "brim_media") or die "missing symbol";
DynaLoader::dl_install_xsub("main::brim_media", $sym);
brim_media();
