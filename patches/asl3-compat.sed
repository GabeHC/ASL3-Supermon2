# Normalize older web-root assumptions to Debian 12 defaults where present.
s#/srv/http/#/var/www/html/#g
s#/var/www/supermon2#/var/www/html/supermon2#g
