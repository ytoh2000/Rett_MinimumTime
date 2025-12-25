function [pass, fileList, report] = atclv2_testEEG_screen(~, fileList, param)

fprintf('\n');

%% NOTES

%% INITIALIZE VARIABLES
report = {};
pass = {};

savePath = [param.runPath param.outFolder];

if ~exist(savePath, 'dir')
    mkdir(savePath)
end

% In the log table, only include rows in the fileList.
% Extra entries in log table happens when the file encountered error in the
% earlier steps.
logTablePath = dir(fullfile(param.runPath, param.inFolder, '*.xlsx'));
logTable = readtable(fullfile(logTablePath.folder, logTablePath.name));

fileNames = cellfun(@(x) getRawFileName_proc(x, 'HP'), fileList(:,4), 'UniformOutput', false);


[~, logExcl] = setdiff(logTable.fileName, fileNames);

logTable(logExcl,:) = [];

exclLog = {};

try

    % Get relevant metrics
    log_fileName = logTable.fileName;
    lof_adapthresh = logTable.Prep_LOF_Adapthresh;
    lof_meanGood = logTable.Prep_LOF_meanGood;

    dwnsmplFactor = logTable.Prep_srate_dwnsmpl(1) / logTable.Raw_srate(1);
    percAccepted = logTable.Post_nPnts ./ (logTable.Raw_nPnts * dwnsmplFactor);
    lenAccepted = logTable.Post_nPnts;

    % Exclude participants with nan
    exclInd = find(isnan(lof_meanGood));

    if ~isempty(exclInd)
        exclLog = [exclLog; {log_fileName{exclInd}, exclInd, 'Mean Good LOF is NaN'}];
    end

    log_fileName(exclInd) = [];
    lof_adapthresh(exclInd) = [];
    lof_meanGood(exclInd) = [];
    percAccepted(exclInd) = [];
    lenAccepted(exclInd) = [];


    %% Screen

    % Screen recordings based on SD of mean LOF scores of good channels and
    % final LOF threshold
    cutoff_meanGood = mean(lof_meanGood) + param.sd * std(lof_meanGood);
    cutoff_adapthresh = mean(lof_adapthresh) + param.sd * std(lof_adapthresh);
    cutoff_lenAccepted = mean(lenAccepted) - param.sd * std(lenAccepted);

    % Exclude based on:
    % - Mean LOF scores of good channels
    % - Final adaptive threshold
    % - Percentage of accepted data
    % - Length of data

    ind_meanGood = find(lof_meanGood > cutoff_meanGood);
    ind_adapthresh = find(lof_adapthresh > cutoff_adapthresh);
    ind_percAccepted = find(percAccepted < param.rejPercent);
    ind_lenAccepted = find(lenAccepted < cutoff_lenAccepted);

    % indices for each criterion (as you already have)
    % ind_meanGood, ind_adapthresh, ind_percAccepted, ind_lenAccepted
    
    % 1) Collect all excluded indices (keep ascending order; use 'stable' if needed)
    exclInd = unique([ind_meanGood; ind_adapthresh; ind_percAccepted; ind_lenAccepted], 'sorted'); % or 'stable'
    
    % 2) Names and index-lists side-by-side
    critNames = {'meanGood','adapthresh','lowPercAccepted','lenAccepted'};
    critIdx   = {ind_meanGood, ind_adapthresh, ind_percAccepted, ind_lenAccepted};
    
    % 3) Build a logical matrix: M(i,c) = true if exclInd(i) is in critIdx{c}
    M = false(numel(exclInd), numel(critIdx));
    for c = 1:numel(critIdx)
        [tf, loc] = ismember(critIdx{c}, exclInd);
        M(loc(tf), c) = true;
    end
    
    % 4) Make per-row messages by joining all matching criterion names
    screenMessage = cell(numel(exclInd),1);
    for i = 1:numel(exclInd)
        screenMessage{i} = strjoin(critNames(M(i,:)), ', ');
        % If you prefer an empty to be 'OK' or similar:
        % if isempty(screenMessage{i}), screenMessage{i} = 'OK'; end
    end
    

    subplot(4,1,1)
    b = bar(lof_meanGood);

    b.FaceColor = 'b';
    b.FaceColor = 'flat';
    colors = repmat([0 0 1], length(lof_meanGood), 1); % Default blue color
    colors(exclInd, :) = repmat([1 0 0], length(exclInd), 1); % Red color for special indices
    b.CData = colors;

    yline(cutoff_meanGood)
    title("Mean LOF values from good channels")
    ylabel("Mean LOF")

    subplot(4,1,2)
    c = bar(lof_adapthresh);

    c.FaceColor = 'b';
    c.FaceColor = 'flat';
    colors = repmat([0 0 1], length(lof_meanGood), 1); % Default blue color
    colors(exclInd, :) = repmat([1 0 0], length(exclInd), 1); % Red color for special indices
    c.CData = colors;


    yline(cutoff_adapthresh)
    title("Final LOF threshold")
    ylabel("Final LOF threshold")

    subplot(4,1,3)
    d = bar(percAccepted);

    d.FaceColor = 'b';
    d.FaceColor = 'flat';
    colors = repmat([0 0 1], length(lof_meanGood), 1); % Default blue color
    colors(exclInd, :) = repmat([1 0 0], length(exclInd), 1); % Red color for special indices
    d.CData = colors;

    yline(param.rejPercent)
    title("Percent Data Accepted")
    ylabel("Percent Data Accepted")

    subplot(4,1,4)
    e = bar(lenAccepted);

    e.FaceColor = 'b';
    e.FaceColor = 'flat';
    colors = repmat([0 0 1], length(lof_meanGood), 1); % Default blue color
    colors(exclInd, :) = repmat([1 0 0], length(exclInd), 1); % Red color for special indices
    e.CData = colors;

    yline(cutoff_lenAccepted)
    title("Length of Data Accepted")
    ylabel("Length of Data Accepted")

    savename = fullfile(savePath, 'excl_threshold.png');
    saveas(gcf, savename)


    
    exclLog = [exclLog; [log_fileName(exclInd), num2cell(exclInd), screenMessage]];

    exclLogTable = cell2table(exclLog, 'VariableNames', {'Participant', 'Index', 'ExclNote'});

    writetable(exclLogTable, fullfile(savePath, 'exclLog.csv'))

    %% Transfer screened files to out folder

    for i = 1:size(exclLog,1)
        screenInd = contains(fileList(:,4), exclLog{i,1});
        movefile(fileList{screenInd,2}, savePath)
    end



catch what

    fprintf(fid, '%s\n', fileList{i,4});
    warning(['Error in the file ' fileList{i,4}]);

    %errorRec = [errorRec; {fileList{i,4}, what, what.message}];
end


