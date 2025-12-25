function [pass, fileList, report] = atclv2_testEEG_ICLabelReject(~, fileList, param)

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
    tempL = strfind(doneList{dL}, '_ICLabel') - 1;
    doneList{dL} = doneList{dL}(1:tempL);
end

testfL = {};
for fL = 1:size(fileList,1)
    tempL = strfind(fileList{fL,4}, '_ICLabel') - 1;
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

logPath_outFolder = [param.runPath param.outFolder filesep 'log_pipeline_' param.markMethod '_Reject.xlsx'];

if exist(logPath_outFolder)
    logt = readtable(logPath_outFolder);
else
    logPath = [param.runPath param.inFolder filesep 'log_pipeline_' param.markMethod '.xlsx'];
    logt = readtable(logPath);
end

header = logt.Properties.VariableNames;

    
parfor i = 1:size(fileList,1)
    
try
    
[fid,~] = fopen([savePath filesep 'errorFile.csv'], 'a+');

%% LOAD EEG DATA 
EEG = pop_loadset(fileList{i,2});

%=============================================================================================

if strcmp(param.markMethod, 'ICLabel')

% RUN ICLABEL, DOUBLE CHECK MARA REJECTION AND STORE IC CATEGORY (OPTIONAL)

    log_ICLabelClsCount = zeros(1,7); % Total classified ICs
    log_ICLabelRejCount = zeros(1,8); % Total rejected ICs
    
    % Loop through each IC
    for ic = 1:size(EEG.etc.ic_classification.ICLabel.classifications,1)
        % For each IC, sort the probability and corresponding index to find category
        [~, sortedCat] = sort(EEG.etc.ic_classification.ICLabel.classifications(ic,:), 'descend');
        
        catInd = sortedCat(1); % Category with highest probability
        log_ICLabelClsCount(catInd) = log_ICLabelClsCount(catInd) + 1; % Count number
        log_ICLabelRejCount(catInd) = log_ICLabelRejCount(catInd) + EEG.reject.gcompreject(ic);
        
        if ~EEG.reject.gcompreject(ic) && sum(EEG.etc.ic_classification.ICLabel.classifications(ic, 2:7)) > param.artSumThresh...
                && EEG.etc.ic_classification.ICLabel.classifications(ic, 1) < 0.2
            EEG.reject.gcompreject(ic) = 1;
            log_ICLabelRejCount(8) = log_ICLabelRejCount(8) + EEG.reject.gcompreject(ic);
        end
        
    end
    
    log_rejInd_ICL = num2str(find(EEG.reject.gcompreject)');
    log_rejCount_ICL = length(find(EEG.reject.gcompreject));
    
    % CREATE LOG ENTRY AND SAVE TEMPORARY LOG FILE
    
    headerUpdate = {'ICLabel_rejInd', 'ICLabel_nRej'};
    
    logEntry = [{log_rejInd_ICL, log_rejCount_ICL},...
        num2cell(log_ICLabelClsCount), num2cell(log_ICLabelRejCount)];
    
    ICLabelcat = cellfun(@(x) strrep(x, ' ', '_'), EEG.etc.ic_classification.ICLabel.classes, 'UniformOutput', false);
    ICLabelcat_Cls = cellfun(@(x) ['Cls_' x], ICLabelcat, 'UniformOutput', false);
    ICLabelcat_Rej = cellfun(@(x) ['Rej_' x], ICLabelcat, 'UniformOutput', false);
    
    headerUpdate = [headerUpdate ICLabelcat_Cls ICLabelcat_Rej, {'ArtProbSum80'}];
    

elseif strcmp(param.markMethod, 'SASICA')
    headerUpdate = {'SASICA_log_dummy'};

    logEntry = {'Yes'};

    

elseif strcmp(param.markMethod, 'ADJUST')
    headerUpdate = {'ICLabel_rejInd', 'ICLabel_nRej'};
    EEG.reject.gcompreject = reshape(EEG.reject.gcompreject, numel(EEG.reject.gcompreject),1);

    log_rejInd_ADJ = num2str(find(EEG.reject.gcompreject)');
    log_rejCount_ADJ = length(find(EEG.reject.gcompreject));

    logEntry = {log_rejInd_ADJ, log_rejCount_ADJ};

end

updateLog = cell2table(logEntry, 'VariableNames', headerUpdate);
writetable(updateLog, [savePath filesep 'tmpLog_' fileList{i,4} '_' param.markMethod '.xlsx']);

%% REMOVE MARKED ICS

remCompsFinal = find(EEG.reject.gcompreject);
EEG = pop_subcomp( EEG, remCompsFinal, 0);

%% CREATE SAVEPATH
savename = [savePath filesep fileList{i,4} '_' param.markMethod];
EEG = pop_saveset(EEG, 'filename', savename);

catch what
    
    fprintf(fid, '%s\n', fileList{i,4});
    warning(['Error in the file ' fileList{i,4}]);
    
    %errorRec = [errorRec; {fileList{i,4}, what, what.message}];
end

fclose(fid);

end


%% COMBINE LOG AND SAVE EXCEL FILE

if isempty(fileList)
    warning('All files have been processed in the previous run!')
else
    logtUpdate = logt;

    for iLog = 1:size(fileList,1)
        try

            tempLogPath = [savePath filesep 'tmpLog_' fileList{iLog,4} '_' param.markMethod '.xlsx'];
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
    writetable(logtUpdate, [savePath filesep 'log_pipeline_' param.markMethod '_Reject.xlsx']);
end
