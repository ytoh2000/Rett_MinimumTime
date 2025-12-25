function [pass, fileList, report] = atclv2_testEEG_ICMarkComps(~, fileList, param)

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
% 
doneList = dir([savePath filesep '*.set']);
doneList = doneList(contains({doneList.name}, '.set', 'IgnoreCase', true));
doneList = {doneList.name};
for dL = 1:length(doneList)
    tempL = strfind(doneList{dL}, '_ICLabel') - 1;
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



%% INITIALIZE LOG VARIABLES
% Read the log Excel file as a table
logPath_outFolder = [param.runPath param.outFolder filesep 'log_pipeline_' param.markMethod '.xlsx'];

if exist(logPath_outFolder)
    logt = readtable(logPath_outFolder);
else
    logPath = [param.runPath param.inFolder filesep 'log_pipeline_ICA.xlsx'];
    logt = readtable(logPath);
end

header = logt.Properties.VariableNames;

headerUpdate = {'MarkMethod', 'MarkedComps'};


parfor i = 1:size(fileList,1)

    try

        [fid,~] = fopen([savePath filesep 'errorFile.csv'], 'a+');

        %% LOAD EEG DATA
        EEG = pop_loadset(fileList{i,2});

        % Just to remove existing ICLabel records
        try EEG.etc = rmfield(EEG.etc, 'ic_classification'); end
        try EEG.reject.gcompreject = false(length(EEG.reject.gcompreject),1); end


        %=============================================================================================

        if strcmp(param.markMethod, 'ICLabel')
            %% RUN ICLabel

            rejThreshold = param.rejThreshold;

            EEG = pop_iclabel(EEG, 'default');
            EEG = pop_icflag(EEG, rejThreshold);

            %=============================================================================================

        elseif strcmp(param.markMethod, 'SASICA')
            %
            %% RUN SASICA

            cfg = SASICA('getdefs');
            cfg.autocorr.enable = 1;    %Autocorrelation
            cfg.focalcomp.enable = 1;   %Focal components
            cfg.trialfoc.enable = 1;    %Focal trial activity
            cfg.SNR.enable = 1;         %Signal to noise ratio
            cfg.resvar.enable = 0;      %Dipole fit residual variance
            cfg.EOGcorr.enable = 0;     %EOG correlation
            cfg.chancorr.enable = 1;    %Bad channel correlation
            cfg.FASTER.enable = 0;      %FASTER selection
            cfg.ADJUST.enable = 0;      %ADJUST selection
            cfg.opts.noplot = 1;        %Plot outputs of rejection? (0 = yes, 1=no)

            EEG = eeg_SASICA(EEG, cfg);

        elseif strcmp(param.markMethod, 'ADJUST')
            %
            %% RUN ADJUST
            repPath = [savePath filesep 'report_ADJUST'];

            if ~exist(repPath, 'dir')
                mkdir(repPath)
            end

            subN = getRawFileName(fileList{i,4});

            repPathSub = strcat([repPath, filesep, 'ADJUST_REPORT_', subN, '.txt']);
            try

                [art, horiz, vert, blink, disc,...
                    soglia_DV, diff_var, soglia_K, med2_K, meanK, soglia_SED, med2_SED, SED, soglia_SAD, med2_SAD, SAD, ...
                    soglia_GDSF, med2_GDSF, GDSF, soglia_V, med2_V, nuovaV, soglia_D, maxdin]=ADJUST(EEG,repPathSub);

            catch what
                EEG = pop_runica(EEG, 'icatype', 'runica');
                EEG = eeg_checkset(EEG);

                [art, horiz, vert, blink, disc,...
                    soglia_DV, diff_var, soglia_K, med2_K, meanK, soglia_SED, med2_SED, SED, soglia_SAD, med2_SAD, SAD, ...
                    soglia_GDSF, med2_GDSF, GDSF, soglia_V, med2_V, nuovaV, soglia_D, maxdin]=ADJUST(EEG,repPathSub);

            end

            % Get unique ADJUST components
            %(one component may belong to multiple artifact categories)
            remComps = [horiz, vert, blink, disc];
            remComps = unique(remComps);

            EEG.reject.gcompreject(remComps) = 1;

        end

        %% CREATE LOG ENTRY AND SAVE TEMPORARY LOG FILE

        markMethod = param.markMethod;

        markedComps = find(EEG.reject.gcompreject);
        if isempty(markedComps); markedComps = 0; end
        markedComps = join(string(markedComps), ',');

        logEntry = {markMethod, markedComps};

        updateLog = cell2table(logEntry, 'VariableNames', headerUpdate);
        writetable(updateLog, [savePath filesep 'tmpLog_' fileList{i,4} '_' param.markMethod '.xlsx'], 'FileType', 'spreadsheet');
        

        %% CREATE SAVEPATH
        savename = [savePath filesep fileList{i,4} '_' param.markMethod];
        EEG = pop_saveset(EEG, 'filename', savename);

    catch what

        fprintf(fid, '%s\n', fileList{i,4});
        warning(['Error in the file ' fileList{i,4}]);

        errorRec = [errorRec; {fileList{i,4}, what, what.message}];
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
    writetable(logtUpdate, [savePath filesep 'log_pipeline_' param.markMethod '.xlsx']);
end