function rawName = getRawFileName_proc(filename, stepStr)

    tempStr = strsplit(filename, '_');

    inclIdx = 1:find(contains(tempStr, stepStr))-1;

    rawName = strjoin(tempStr(inclIdx), '_');


end