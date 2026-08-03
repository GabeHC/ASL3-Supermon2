# Convert classic string offset syntax ($var{0}) to PHP 8-compatible syntax ($var[0]).
s/\$([A-Za-z_][A-Za-z0-9_]*)\{([0-9]+)\}/\$\1[\2]/g
