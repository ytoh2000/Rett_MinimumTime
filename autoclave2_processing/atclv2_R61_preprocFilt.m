function [pass, fileList, report] = atclv2_R61_preprocFilt(~, fileList, param)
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

% selInd = cell2mat(cellfun(@(x) contains(x, 'REST'), fileList(:,4), 'UniformOutput', false));
%
% fileList = fileList(selInd,:);

%% CHECK FOR CHANNEL SELECTION
try param.rename; catch param.rename = {}; end
try param.unused; catch param.unused = {}; end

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

header = {'fileName', 'projName',...
    'Raw_Ext', 'Raw_nChan', 'Raw_unusedChan', 'Raw_srate', 'Raw_nPnts',...
    'Conv_Notes',...
    'Prep_Chanloc', 'Prep_srate_dwnsmpl', 'Prep_HPfreq', 'Prep_LPfreq', 'Prep_NFfreq', 'Prep_reref'};

logPath = [param.runPath param.outFolder filesep 'log_pipeline_prepFilt.xlsx'];

if exist(logPath)
    logt = readtable(logPath);
end

%%
errSubInd = [];

for iSub = 1:size(fileList,1)

    try

        suffixStack = [];

        %% LOAD EEG DATA AND CONVERT TO EEGLAB FORMAT

        if contains(fileList{iSub,5}, 'set')
            % Check extension of the file and load accordingly
            EEG = pop_loadset(fileList{iSub,2});
        else
            EEG = pop_fileio(fileList{iSub,2});
        end


        % Define log variables for conversion
        log_fileName = fileList{iSub,4};                          % log: fileName
        log_projName = param.projName;                            % log: projName
        log_extEEG = fileList{iSub,5};                            % log: Raw_Ext
        log_srateEEG = EEG.srate;                                 % log: Raw_srate
        log_pntsEEG = EEG.pnts;                                   % log: Raw_nPnts
        log_notesConv = '';                                       % log: Conv_Notes

        %=============================================================================================

        %% SELECT CHANNELS AND CONVERT IT TO 10-20

        if ~isempty(param.rename)
            selInd = cell2mat(param.rename(:,2));

            EEG = pop_select(EEG, 'channel', selInd);

            for iCh = 1:size(param.rename,1)
                EEG.chanlocs(iCh).labels = param.rename{iCh,1};
            end
        end

        %% DROP UNUSED CHANNELS

        if ~isempty(param.unused)
            chanList = {EEG.chanlocs.labels};
            chanRem = find(contains(chanList, param.unused));

            EEG = pop_select(EEG, 'rmchannel', chanRem);
            EEG = eeg_checkset(EEG);
        end

        log_nChanEEG = EEG.nbchan;                            % log: Raw_nChan
        log_unusedChan = strjoin(param.unused, ',');

        %% Notch fliter & High-pass filter

        % Perform band-pass filtering
        EEG = pop_eegfiltnew(EEG, param.locutoff, param.hicutoff);
        EEG = eeg_checkset(EEG);

        lc = strrep(num2str(param.locutoff), '.', 'p');
        hc = num2str(param.hicutoff);

        suffixStack = [suffixStack, '_HP', lc];
        if ~isempty(hc); suffixStack = [suffixStack, '_LP', hc]; end

        % Perform notch filtering
        EEG = pop_eegfiltnew(EEG, param.notch-1, param.notch+1, [], 1);
        EEG = eeg_checkset(EEG);

        nt = num2str(param.notch);
        suffixStack = [suffixStack, '_NF' nt];
        %=============================================================================================

        %% DOWNSAMPLE THE DATA

        if EEG.srate > param.resampleRate
            EEG = pop_resample(EEG, param.resampleRate);
            EEG = eeg_checkset(EEG);

            suffixStack = [suffixStack, '_resmpl' num2str(param.resampleRate)];
        end

        %% RE-REFERENCE
        if strcmp(param.reref, 'average')
            EEG = pop_reref(EEG, []);
            EEG = eeg_checkset(EEG);
            suffixStack = [suffixStack, '_refAvg'];
        end


        %% CREATE LOG ENTRY AND SAVE TEMPORARY LOG FILE
        log_Chanloc = 'default';
        log_dwnsmpl = param.resampleRate;
        log_HPfreq = param.locutoff;
        log_LPfreq = param.hicutoff;
        log_NFfreq = param.notch;
        log_reref = param.reref

        logEntry = {log_fileName, log_projName,...
            log_extEEG, log_nChanEEG, log_unusedChan, log_srateEEG, log_pntsEEG,...
            log_notesConv,...
            log_Chanloc, log_dwnsmpl, log_HPfreq, log_LPfreq, log_NFfreq, log_reref};

        updateLog = cell2table(logEntry, 'VariableNames', header);
        writetable(updateLog, [savePath filesep 'tmpLog_' fileList{iSub,4} '.xlsx']);

        %% SAVE PREPROCESSED FILE

        savename = [savePath filesep fileList{iSub,4} suffixStack];

        EEG = pop_saveset(EEG, 'filename', savename);


    catch what

        warning('check your code!!!!!!!!!!!!!!')
        keyboard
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

logtStack = {};

for iLog = 1:size(fileList,1)
    try

        tempLogPath = [savePath filesep 'tmpLog_' fileList{iLog,4} '.xlsx'];
        tempLogt = readtable(tempLogPath);

        logtStack = [logtStack; table2cell(tempLogt)];

        delete(tempLogPath)
    catch
    end
end


logCombined_t = cell2table(logtStack, 'VariableNames', header);

if exist(logPath)
    logCombined_t = [logt; logCombined_t];
end

% Write to CSV file
writetable(logCombined_t, [savePath filesep 'log_pipeline_prepFilt.xlsx']);


end
% End of main function
