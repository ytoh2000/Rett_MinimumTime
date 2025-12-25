function [pass, fileList, report] = atclv2_testEEG_postproc(~, fileList, param)

fprintf('\n');

%% NOTES

%% INITIALIZE VARIABLES
report = {};
pass = {};
errorRec = {};

savePath = [param.runPath param.outFolder];

if ~exist(savePath, 'dir')
    mkdir(savePath)
end

%% REMOVE PROCESSED FILES FROM FILELIST
fileListAll = fileList;

doneList = dir([savePath filesep '*.set']);
doneList = doneList(contains({doneList.name}, '.set', 'IgnoreCase', true));
doneList = {doneList.name};
for dL = 1:length(doneList)
    tempL = strfind(doneList{dL}, '_HP') - 1;
    doneList{dL} = doneList{dL}(1:tempL);
end

testfL = {};
for fL = 1:size(fileList,1)
    tempL = strfind(fileList{fL,4}, '_HP') - 1;
    testfL{fL} = fileList{fL,4}(1:tempL);
end

runThis = zeros(1,size(fileList,1));
for fL = 1:size(fileList,1)
    if ~any(ismember(doneList, testfL{fL}))
        runThis(fL) = 1;
    end
end

fileList = fileList(logical(runThis),:);


%% INITIALIZE LOG VARIABLES
% Read the log Excel file as a table

logPath_outFolder = [param.runPath param.outFolder filesep 'log_pipeline_postproc.xlsx'];

if exist(logPath_outFolder)
    logt = readtable(logPath_outFolder);
else
    logPath = [param.runPath param.inFolder filesep 'log_pipeline_ICLabel_Reject.xlsx'];
    logt = readtable(logPath);
end

header = logt.Properties.VariableNames;

headerUpdate = {'Post_CRwin', 'Post_LPcutoff', 'Post_PercWinRej', 'Post_nPnts', 'Post_PercAccepted'};

    
parfor i = 1:size(fileList,1)
    
try
    suffixStack = [];
    
[fid,~] = fopen([savePath filesep 'errorFile.csv'], 'a+');

%% LOAD EEG DATA 
EEG = pop_loadset(fileList{i,2});

%% APPLY CLEAN_RAWDATA FUNCTION
% -----------------------------------------------------------------------------------------------------------------------------
%       |       Criterion          | Values            |  Explanation                                                         |
% ----------------------------------------------------------------------------------------------------------------------------|
inputs = {'FlatlineCriterion',      'off',...  % | Maximum tolerated flatline duration in seconds (def: 5)           |
        'ChannelCriterion',         'off',...    % | Rej if chan is correlated with others less than thresh (def: .85) |
        'LineNoiseCriterion',       'off',...           % | Rej if chan has more line noise than signal in unit of SD (def: 4)   |
        'Highpass',                 'off',...           % | Apply high-pass filter to the data, but already done (def: 'off')    |
        'BurstCriterion',           'off',...     % | Find segment of data to clean based on cleanest portion (def: 20)    |
        'WindowCriterion',          param.winCr};       % | Tolerance for maximum percentage of contamintion for chan (def: .25) |
% -----------------------------------------------------------------------------------------------------------------------------

len_preCR = size(EEG.data,2);

EEG = pop_clean_rawdata(EEG, inputs{:});
EEG = eeg_checkset(EEG);

len_postCR = size(EEG.data,2);

log_post_CRwin = param.winCr;
log_postPercWinRej = round((len_preCR - len_postCR)/len_preCR, 3, 'significant');
log_postnPts = EEG.pnts;


% CONSTRUCT SUFFIX
WINcr = inputs{12};
try WINcr = num2str(WINcr); end
try WINcr = WINcr(3:4); catch WINcr = WINcr; end

suffixStack = [suffixStack '_WINcr_', strrep(WINcr, '0.', 'p')];

%% Low pass filter

if param.hicutoff ~= 0
    EEG = pop_eegfiltnew(EEG, [], param.hicutoff);
    EEG = eeg_checkset(EEG);
end

suffixStack = [suffixStack, '_LP' num2str(param.hicutoff)];

log_postLPcutoff = num2str(param.hicutoff); % Total rejected ICs


%% Rotate nose direction if set

if param.rotateNosedir
    EEG.chaninfo.nosedir = '-Y';
end

rawFileName = getRawFileName_proc(fileList{i,4}, 'HP');
orig_Idx = find(strcmp(rawFileName, logt.fileName));
orig_nPnts = logt.Raw_nPnts(orig_Idx);
orig_smpl = logt.Raw_srate(orig_Idx);

log_percAccepted = EEG.pnts/orig_nPnts * orig_smpl / EEG.srate;


logEntry = {log_post_CRwin, log_postLPcutoff, log_postPercWinRej, log_postnPts, log_percAccepted};

updateLog = cell2table(logEntry, 'VariableNames', headerUpdate);
writetable(updateLog, [savePath filesep 'tmpLog_' fileList{i,4} '_postproc.xlsx']);


%% CREATE SAVEPATH
savename = [savePath filesep fileList{i,4} '_postproc' suffixStack];
EEG = pop_saveset(EEG, 'filename', savename);

fclose(fid);

catch what
    
    fprintf(fid, '%s\n', fileList{i,4});
    warning(['Error in the file ' fileList{i,4}]);
    
    errorRec = [errorRec; {fileList{i,4}, what, what.message}];
end

end


%% COMBINE LOG AND SAVE EXCEL FILE

if isempty(fileList)
    warning('All files have been processed in the previous run!')
else
    logtUpdate = logt;

    for iLog = 1:size(fileList,1)
        try

            tempLogPath = [savePath filesep 'tmpLog_' fileList{iLog,4} '_postproc.xlsx'];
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
    writetable(logtUpdate, [savePath filesep 'log_pipeline_postproc.xlsx']);
end
