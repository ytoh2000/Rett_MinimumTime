function [pass, fileList, report] = atclv2_R61_postASRICA(~, fileList, param)

fprintf('\n');

%% NOTES


%% INITIALIZE VARIABLES
report = {};
pass = {};

savePath = [param.runPath param.outFolder];
if ~exist(savePath, 'dir')
    mkdir(savePath)
end

try param.doEpoch; catch param.doEpoch = 0; end



%% REMOVE PROCESSED FILES FROM FILELIST

fileListAll = fileList;

doneList = dir([savePath filesep '*.set']);
doneList = doneList(contains({doneList.name}, '.set', 'IgnoreCase', true));
doneList = {doneList.name};
for dL = 1:length(doneList)
    tempL = strfind(doneList{dL}, '_interp') - 1;
    if ~isempty(tempL)
        doneList{dL} = doneList{dL}(1:tempL);
    end
end

testfL = {};
for fL = 1:size(fileList,1)
    tempL = strfind(fileList{fL,4}, '_HP') - 1;
    if isempty(tempL)
        testfL{fL} = fileList{fL,4};
    else
        testfL{fL} = fileList{fL,4}(1:tempL);
    end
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

logPath_outFolder = [param.runPath param.outFolder filesep 'log_pipeline_ICA.xlsx'];

if exist(logPath_outFolder)
    logt = readtable(logPath_outFolder);
else
    logPath = [param.runPath param.inFolder filesep 'log_pipeline_prepASR.xlsx'];
    logt = readtable(logPath);
end

header = logt.Properties.VariableNames;

if param.doEpoch
    headerUpdate = {'Ep_min', 'Ep_max', 'ICA_rank', 'ICAduration'};
else
    headerUpdate = {'ICA_rank', 'ICAduration'};
end

parfor iSub = 1:size(fileList,1)

    try

        suffixStack = [];

        %% LOAD EEG DATA
        EEG = pop_loadset(fileList{iSub,2});
        %=============================================================================================

        % Get old reference scheme
        oldRef = EEG.ref;

        %% INTERPOLATE

        % test whether the file was recorded with EGI system
        interpFilePath = fullfile(param.utilPath, param.interpFile);
        chanlocLoad = load(interpFilePath);
        chanlocInterp = chanlocLoad.chanloc;

        EEG = pop_interp(EEG, chanlocInterp, 'spherical');
        EEG.ref = oldRef;
        
        for iCh = 1:EEG.nbchan
            EEG.chanlocs(iCh).ref = oldRef;
        end

        EEG = eeg_checkset(EEG);

        suffixStack = [suffixStack, '_interp'];
        %=============================================================================================

        %% EPOCH AROUND EVENT MARKER

        if param.doEpoch
            EEG = pop_epoch(EEG, param.epEvents, param.epRange);
            EEG = eeg_checkset(EEG);
    
            suffixStack = [suffixStack, '_epoch'];
        end

        tic
        %% RUN ICA

        tmpdata = reshape( EEG.data, EEG.nbchan, EEG.pnts*EEG.trials);
        nRank = getrank(double(tmpdata(:,1:min(3000, size(tmpdata,2)))), 0);

        EEG = pop_runica(EEG, 'icatype', 'runica');
        EEG = eeg_checkset(EEG);

        suffixStack = [suffixStack, '_ICA'];
        %=============================================================================================

        log_ICAduration = toc;

        %% CREATE LOG ENTRY AND SAVE TEMPORARY LOG FILE

        if param.doEpoch
            log_epochMin = param.epRange(1);
            log_epochMax = param.epRange(2);
          
            logEntry = {log_epochMin, log_epochMax, nRank, log_ICAduration};
        else
            logEntry = {nRank, log_ICAduration};
        end

        updateLog = cell2table(logEntry, 'VariableNames', headerUpdate);

        writetable(updateLog, [savePath filesep 'tmpLog_' fileList{iSub,4} '.xlsx']);


        %% SAVE PREPROCESSED FILE
        savename = [savePath filesep fileList{iSub,4} suffixStack];

        EEG = pop_saveset(EEG, 'filename', savename);

    catch what
        %printing error
        whatLines = '';
        for i = 1:length(what.stack)
            whatLines = [whatLines, num2str(what.stack(i).line), ' '];
        end
        msg = ['Error in lines: ' whatLines newline ...
            'Error message: ' what.message newline ...
            'Error ID: ' what.identifier newline];
        disp(msg);

        errPath = [param.runPath filesep param.inFolder '_errorSubs'];

        if ~exist(errPath, 'dir')
            mkdir(errPath)
        end
        % sub-6104-06_ses-6month_task-AEP_eeg_HP1_LP80_NF60_resmpl200_ASRfl_5_ASRch_off_ASRsd_20_WINcr_p25_wl_2_wlRef_1_maxBC_def
        % sub-6104-06_ses-6month_task-AEP_eeg_HP1_LP80_NF60_resmpl200_ASRfl_5_ASRch_off_ASRsd_20_WINcr_p25_wl_2_wlRef_1_maxBC_def
        errSubPath = [errPath filesep fileList{iSub,4} fileList{iSub,5}];
        [SUCCESS,MESSAGE,MESSAGEID] = copyfile(fileList{iSub,2}, errSubPath, 'f');
    
        errDatPath = [param.runPath filesep param.inFolder filesep fileList{iSub,4} '.fdt'];
        errDatDest = [errPath filesep fileList{iSub,4} '.fdt'];
    
        [SUCCESS,MESSAGE,MESSAGEID] = copyfile(errDatPath, errDatDest, 'f');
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
    writetable(logtUpdate, [savePath filesep 'log_pipeline_ICA.xlsx']);
end

end


% Function borrowed from pop_runica source code
% Will compute rank of the data
function tmprank2 = getrank(tmpdata, pca_opt)
    
    tmprank = rank(tmpdata);
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %Here: alternate computation of the rank by Sven Hoffman
    %tmprank = rank(tmpdata(:,1:min(3000, size(tmpdata,2)))); old code
    covarianceMatrix = cov(tmpdata', 1);
    [~, D] = eig (covarianceMatrix);
    rankTolerance = 1e-7;
    tmprank2=sum (diag (D) > rankTolerance);
    if tmprank ~= tmprank2
        if nargin >= 2 && pca_opt ~= 0
            fprintf('Warning: fixing rank computation inconsistency (%d vs %d) most likely because running under Linux 64-bit Matlab, taking the minimum\n', tmprank, tmprank2);
        end
        tmprank2 = min(tmprank, tmprank2);
    end
end