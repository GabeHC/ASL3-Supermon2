/^function AMIget_response\(/,/^}/c\
function AMIget_response($fp, $actionID) {\
    while (TRUE) {\
        $str = fgets($fp);\
        if ($str === FALSE) {\
            return("");\
        }\
\
        # Looking for our actionID\
        if ("ActionID: $actionID" == trim($str)) {\
            $response = $str;\
            while (TRUE) {\
                $str = fgets($fp);\
                if ($str === FALSE) {\
                    return($response);\
                }\
\
                if (trim($str) !== '') {\
                    $response .= $str;\
                } else {\
                    return($response);\
                }\
            }\
        }\
    }\
}

/^function AMIcommand\(/,/^}/c\
function AMIcommand($fp, $cmdString) {\
\
    // AMI needs an ActionID so we can find our own response\
    $actionRand = mt_rand();\
    $actionID = 'cpAction_' . $actionRand;\
\
    if ((@fwrite($fp,"ACTION: COMMAND\\r\\nCOMMAND: $cmdString\\r\\nActionID: $actionID\\r\\n\\r\\n")) > 0 ) {\
        $rptStatus = AMIget_response($fp, $actionID);\
        $resultlist = preg_split('/\\r?\\n/', $rptStatus);\
        $output = array();\
        $fallback = array();\
\
        foreach ($resultlist as $line) {\
            $line = trim($line);\
            if ($line === '') {\
                continue;\
            }\
\
            if (stripos($line, 'Output:') === 0) {\
                $output[] = ltrim(substr($line, 7));\
                continue;\
            }\
\
            if (preg_match('/^(Response|ActionID|Message|Privilege|Event):/i', $line)) {\
                continue;\
            }\
\
            if ($line === '--END COMMAND--') {\
                continue;\
            }\
\
            $fallback[] = $line;\
        }\
\
        if (count($output) > 0) {\
            // Supermon2 astlookup expects a single line for rpt lookup responses.\
            if (preg_match('/^\\s*rpt\\s+lookup\\s+/i', $cmdString)) {\
                $lookupLine = $output[0];\
\
                // Preserve older/legacy format if Method/Actual fields are already present.\
                if (stripos($lookupLine, 'Method:') !== FALSE && stripos($lookupLine, 'Actual:') !== FALSE) {\
                    return($lookupLine);\
                }\
\
                // Asterisk 22 commonly returns: "Node: NNNN Data: radio@host:port/node,NONE".\
                if (preg_match('/^Node:\\s*([0-9]+)\\s+Data:\\s*(.+)$/i', $lookupLine, $m) === 1) {\
                    $nodeId = $m[1];\
                    $data = trim(preg_replace('/,.*/', '', $m[2]));\
                    return("Node: $nodeId,Method: DNS,Actual: DNS,Data: $data");\
                }\
\
                return($lookupLine);\
            }\
\
            return(implode("\\n", $output));\
        }\
\
        if (count($fallback) > 0) {\
            return(implode("\\n", $fallback));\
        }\
\
        // Backward-compatibility fallback for older AMI variants.\
        if (isset($resultlist[1])) {\
            return(trim($resultlist[1]));\
        }\
\
        return(trim($rptStatus));\
    } else {\
        return ("Get node $cmdString failed!");\
    }\
\
}