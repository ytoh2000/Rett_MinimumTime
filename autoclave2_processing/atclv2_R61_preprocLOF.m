function [pass, fileList, report] = atclv2_R61_preprocLOF(~, fileList, param)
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
    tempL = strfind(doneList{dL}, '_LOF') - 1;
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
try
    logPath = [param.runPath param.inFolder filesep 'log_pipeline_spltBlock.xlsx'];
    logt = readtable(logPath);
catch
    logPath_outFolder = [param.runPath param.outFolder filesep 'log_pipeline_prepLOF.xlsx'];

    if exist(logPath_outFolder)
        logt = readtable(logPath_outFolder);
    else
        logPath = [param.runPath param.inFolder filesep 'log_pipeline_prepFilt.xlsx'];
        logt = readtable(logPath);
    end
end

header = logt.Properties.VariableNames;
headerUpdate = {'Prep_LOF_Flatline', 'Prep_LOF_Thresh', 'Prep_LOF_AdaptCutoff', 'Prep_LOF_Adapthresh', ...
    'Prep_LOF_nChanRej', 'Prep_LOF_FlatChanInd', 'Prep_LOF_FlatChanList',...
    'Prep_LOF_BadChanInd', 'Prep_LOF_BadChanList',  'Prep_LOF_val', 'Prep_LOF_meanGood'};


errSubInd = [];

%% Check for parameters
try param.LOFflatLine; catch; param.LOFflatLine = 5; end
try param.LOFthresh; catch; param.LOFthresh = 2.5; end
try param.LOFadapt; catch; param.LOFadapt = 10; end

for iSub = 1:size(fileList,1)

    try
        suffixStack = [];

        flatChan = {};
        badChan = {};

        %% LOAD EEG DATA 
        EEG = pop_loadset(fileList{iSub,2});

        %% PERFORM BAD CHANNEL REJECTION USING LOCAL OUTLIER FACTOR (LOF) METHOD

        % Inputs:
        %    EEG                      - Band-pass filtered input EEG 
        %    isFlat                   - Set to 1 to detect flat channels in the data (Default: 1)
        %    flatWin                  - Maximum tolerated flatline duration in seconds (Default: 5s)
        %    isLOF                    - Set to 1 to detect outlier channels in the data using Local Outlier Factor (LOF) method (Default: 1)
        %    thresh_lof               - Threshold to decide outlier channels (Default: 2.5)
        %    dist_metric              - Distance metric used in LOF algorithm (Default: sEuclidean)
        %    isAdapt                  - Maximum % of channels that can be removed. if the current thresh_lof removes more than this limit, thresh_lof
        %                               value will be incremented by 1 until LOF doesn't remove more than the given % of channels.
        %    isPeriodogram            - Set to 1 to detect outlier channels in the data using windowed Periodogram analysis (Default: 0)
        %    frange                   - Range of frequency values for periodogram analysis in the format [LowFreq HighFreq] in Hz (Default: [1 20] Hz)
        %    winsize                  - Window Length for periodogram analysis in s (Default: 1s)
        %    winov                    - Window overlap factor for periodogram analysis (Default: 0.66)
        %    pthresh                  - Threshold to decide outlier channels based on Periodogram analysis (Default: 4.5)
        %    isPlot                   - Set to 1 if you want to see the trend of LOF and Periodogram Energy (db) for all channels (default: 1)

        chanAll = {EEG.chanlocs.labels};

        %EEGpre = EEG;

        [EEG, flat_ch, lof_ch, ~, LOF_vec, thresh_lof_update] = NEAR_getBadChannels(EEG, 1, param.LOFflatLine,...
                                                                                         1, param.LOFthresh, 'seuclidean', param.LOFadapt, ...
                                                                                         0,[], [], [], [], 0);        
        badChanIdx = sort([flat_ch lof_ch]);

        EEG = pop_select(EEG, 'nochannel', badChanIdx);

        flatChan = chanAll(flat_ch);
        badChan = chanAll(lof_ch);

        suffixStack = [suffixStack '_LOFfl_' num2str(param.LOFflatLine), '_LOFth_', formatLogStr(param.LOFthresh), '_LOFad_', num2str(param.LOFadapt)];

        %% CREATE LOG ENTRY AND SAVE TEMPORARY LOG FILE
        log_LOFflatline = param.LOFflatLine;
        log_LOFthresh = param.LOFthresh;
        log_LOFadaptcutoff = param.LOFadapt;
        log_LOFadaptthresh = thresh_lof_update;
        log_LOFnChanRej = length(badChan) + length(flatChan);
        log_LOFflatChanInd = strjoin(string(flat_ch), ' ');
        log_LOFflatChan = strjoin(flatChan, ',');
        log_LOFbadChanInd = strjoin(string(lof_ch), ' ');
        log_LOFbadChan = strjoin(badChan, ',');
        log_LOFvec = strjoin(string(round(LOF_vec,2)), ' ');
        log_LOFmeanGood = mean(LOF_vec(setdiff(1:length(LOF_vec), lof_ch)));

        logEntry = {log_LOFflatline, log_LOFthresh, log_LOFadaptcutoff, log_LOFadaptthresh, log_LOFnChanRej,...
                log_LOFflatChanInd, log_LOFflatChan, log_LOFbadChanInd, log_LOFbadChan, log_LOFvec, log_LOFmeanGood};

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
    writetable(logtUpdate, [savePath filesep 'log_pipeline_prepLOF.xlsx']);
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