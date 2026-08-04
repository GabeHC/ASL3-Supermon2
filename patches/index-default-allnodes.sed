/^include\("session\.inc"\);/,/^include\("header\.inc"\);/c\
include("session.inc");\
include_once("authini.php");\
\
$SUPINI = get_ini_name($_SESSION['user']);\
\
if (file_exists($SUPINI)) {\
    $config = parse_ini_file($SUPINI, true);\
\
    if (!empty($config['All Nodes']['nodes'])) {\
        header("Location: " . "link.php?nodes=" . urlencode($config['All Nodes']['nodes']));\
        exit;\
    }\
}\
\
include("header.inc");