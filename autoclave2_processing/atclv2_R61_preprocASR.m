function [pass, fileList, report] = atclv2_R61_preprocASR(~, fileList, param)
% Early preprocessing and ASR

fprintf('\n');

%% NOTES


%% INITIALIZE VARIABLES
report = {};
pass = {};

savePath = [param.runPath param.outFolder];
if ~exist(savePath, 'dir')
    mkdir(savePath)
end

%% REMOVE PROCESSED FILES FROM FILELIST
fileListAll = fileList;
% 
doneList = dir([savePath filesep '*.set']);
doneList = doneList(contains({doneList.name}, '.set', 'IgnoreCase', true));
doneList = {doneList.name};
for dL = 1:length(doneList)
    tempL = strfind(doneList{dL}, '_ASR') - 1;
    doneList{dL} = doneList{dL}(1:tempL);
end

testfL = {};
for fL = 1:size(fileList,1)
    testfL{fL} = fileList{fL,4};
end

runThis = zeros(1,size(fileList,1));
for fL = 1:size(fileList,1)
    if ~any(ismember(doneList, testfL{fL}))
        runThis(fL) = 1;
    end
end

fileList = fileList(logical(runThis),:);

%% 

%% INITIALIZE LOG VARIABLES
% Read the log Excel file as a table
logPath_outFolder = [param.runPath param.outFolder filesep 'log_pipeline_prepASR.xlsx'];

if exist(logPath_outFolder)
    logt = readtable(logPath_outFolder);
else
    logPath = [param.runPath param.inFolder filesep 'log_pipeline_prepLOF.xlsx'];
    logt = readtable(logPath);
end

header = logt.Properties.VariableNames;

headerUpdate = {'Prep_CRasr', 'Prep_CRwin', 'Prep_CRwinLength', 'Prep_CRwinRefLength', 'Prep_CRmaxBC',...
                'Prep_nWinRej', 'Prep_percWinRej'};

errSubInd = [];

%% Check for parameters
try param.asrSD; catch; param.asrSD = 25; end
try param.winCr; catch; param.winCr = 0.25; end
try param.windowLen; catch; param.windowLen = []; end
try param.refWndLen; catch; param.refWndLen = []; end
try param.refMaxBC; catch; param.refMaxBC = []; end

parfor iSub = 1:size(fileList,1)

    try
        suffixStack = [];

        flatChan = {};
        badChan = {};

        %% LOAD EEG DATA
        EEG = pop_loadset(fileList{iSub,2});
        %=============================================================================================

        %% APPLY CLEAN_RAWDATA FUNCTION
        % --------------------------------------------------------------------------------------------------------------------------------|
        %       |       Criterion          | Values            |  Explanation                                                             |
        % --------------------------------------------------------------------------------------------------------------------------------|
        inputs = {'FlatlineCriterion',      'off',...  % | Maximum tolerated flatline duration in seconds (def: 5)               |
                'ChannelCriterion',         'off',...    % | Rej if chan is correlated with others less than thresh (def: .85)     |
                'LineNoiseCriterion',       'off',...           % | Rej if chan has more line noise than signal in unit of SD (def: 4)    |
                'Highpass',                 'off',...           % | Apply high-pass filter to the data, but already done (def: 'off')     |
                'BurstCriterion',           param.asrSD,...     % | Find segment of data to clean based on cleanest portion (def: 20)     |
                'WindowCriterion',          param.winCr,...     % | Tolerance for maximum percentage of contamintion for chan (def: .25)  |
                'WindowLength',             param.windowLen,... % | WindowLength : Length of the statistcs window, in seconds. (def: 0.5) |
                'ReferenceWindowLength',    param.refWndLen,... % | ReferenceWindowLength : Granularity at which EEG time windows are     |
                                                            ... % |     extracted for calibration purposes, in seconds. (def: 1)          |
                'ReferenceMaxBadChannels'   param.refMaxBC      % | ReferenceMaxBadChannels: maximum tolerated fraction of "bad" channels |
                                                                % |     within a given time window of the recording that is considered    |
                                                                % |     acceptable for use as calibration data (def: 0.075)               |
                                                                % |     Reasonable range: 0.05 (very aggressive) to 0.3 (quite lax).      |    
                };
        % -----------------------------------------------------------------------------------------------------------------------------

        len_preCR = size(EEG.data,2);

        if isempty(EEG.event)
            bdry_preCR = 0;
        else
            bdry_preCR = sum(strcmp('boundary', {EEG.event.type}));
        end

        %

        EEG = pop_clean_rawdata_adv(EEG, inputs{:});
        EEG = eeg_checkset(EEG);

        %vis_artifacts(EEG, EEGpre)

        len_postCR = size(EEG.data,2);

        if isempty(EEG.event)
            bdry_postCR = 0;
        else
            bdry_postCR = sum(strcmp('boundary', {EEG.event.type}));

        end

        % CONSTRUCT SUFFIX
        suffixStack = [suffixStack, '_ASRsd_' num2str(inputs{10}) '_WINcr_', formatLogStr(inputs{12})];
        %=============================================================================================

        %% CREATE LOG ENTRY AND SAVE TEMPORARY LOG FILE
        log_CRasr = param.asrSD;
        log_CRwin = param.winCr;
        log_CRwinlen = param.windowLen;
        log_CRrefwinlen = param.refWndLen;
        log_CRmaxBC = param.refMaxBC;

        log_nWinRej = bdry_postCR - bdry_preCR;
        log_percWinRej = round((len_preCR - len_postCR)/len_preCR, 3, 'significant');

        logEntry = {log_CRasr, log_CRwin, log_CRwinlen, log_CRrefwinlen, log_CRmaxBC, log_nWinRej, log_percWinRej};

        updateLog = cell2table(logEntry, 'VariableNames', headerUpdate);
        writetable(updateLog, [savePath filesep 'tmpLog_' fileList{iSub,4} '.xlsx']);

        %% SAVE PREPROCESSED FILE

        savename = [savePath filesep fileList{iSub,4} suffixStack];

        EEG = pop_saveset(EEG, 'filename', savename);


    catch what

        warning('check your code!!!!!!!!!!!!!!')

        errPath = [param.runPath filesep param.inFolder '_errorSubs'];

        if ~exist(errPath, 'dir')
            mkdir(errPath)
        end

        errSubPath = [errPath filesep fileList{iSub,4} fileList{iSub,5}];
        [SUCCESS,MESSAGE,MESSAGEID] = copyfile(fileList{iSub,2}, errSubPath, 'f');

        errDatPath = [param.runPath filesep param.inFolder filesep fileList{iSub,4} '.fdt'];
        errDatDest = [errPath filesep fileList{iSub,4} '.fdt'];

        [SUCCESS,MESSAGE,MESSAGEID] = copyfile(fileList{iSub,2}, errDatPath, 'f');

        %errSubInd = [errSubInd; iSub];
        %report = [report; fileList{iSub,2}];
    end

end

%% COMBINE LOG AND SAVE EXCEL FILE

if isempty(fileList)
    warning('All files have been processed in the previous run!')
else

    logtUpdate = logt;

    for iLog = 1:size(fileList,1)
        try

            tempLogPath = [savePath filesep 'tmpLog_' fileList{iLog,4} '.xlsx'];
            tempLogt = readtable(tempLogPath);

            rawFileName = getRawFileName_proc(fileList{iLog,4}, 'HP');

            origLogIdx = find(strcmp(rawFileName, logt.fileName));

            if isempty(origLogIdx)
                origLogIdx = height(logtUpdate) + 1;
            end

            if origLogIdx > height(logtUpdate)
                logtUpdate{origLogIdx, :} = missing;   % grows table; fills new rows with type-appropriate missing
            end

            varsTemp = tempLogt.Properties.VariableNames;
            for k = 1:numel(varsTemp)
                col = varsTemp{k};
                if ~ismember(col, logtUpdate.Properties.VariableNames)
                    proto = tempLogt{1,col};

                    if iscell(proto)
                        logtUpdate.(col) = cell(height(logtUpdate),1);

                    elseif isnumeric(proto)
                        logtUpdate.(col) = NaN(height(logtUpdate),1);

                    elseif isstring(proto)
                        logtUpdate.(col) = repmat(missing, height(logtUpdate),1);

                    elseif isdatetime(proto) || isduration(proto)
                        logtUpdate.(col) = NaT(height(logtUpdate),1);

                    elseif iscategorical(proto)
                        logtUpdate.(col) = categorical(missing(height(logtUpdate),1));

                    else
                        logtUpdate.(col) = repmat(missing, height(logtUpdate),1);
                    end
                end
            end

            for k = 1:numel(varsTemp)
                col = varsTemp{k};
                if iscell(logtUpdate.(col))
                    % Wrap value in a cell
                    logtUpdate{origLogIdx, col} = {tempLogt{1, col}};
                else
                    % Direct assignment
                    logtUpdate{origLogIdx, col} = tempLogt{1, col};
                end
            end


            delete(tempLogPath)

        catch what
        end

    end
    
    
    % Write to CSV file
    writetable(logtUpdate, [savePath filesep 'log_pipeline_prepASR.xlsx']);
end

end
% End of main function


function logOut = formatLogStr(logIn)

    if ~isempty(logIn)
    
        try logIn = num2str(logIn); end
    
        % Find the position of the decimal point
        decimalPos = strfind(logIn, '.');
    
        % Extract the decimal part as a string
        if ~isempty(decimalPos)
            logOut = ['p' logIn(decimalPos + 1:end)];
        else
            logOut = logIn; % No decimal point found
        end
    else
        logOut = 'def';
    end
end