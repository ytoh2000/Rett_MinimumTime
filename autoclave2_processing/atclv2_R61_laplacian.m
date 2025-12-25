function [pass, fileList, report] = atclv2_testEEG_laplacian(~, fileList, param)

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

logPath_outFolder = [param.runPath param.outFolder filesep 'log_pipeline_laplacian.xlsx'];

if exist(logPath_outFolder)
    logt = readtable(logPath_outFolder);
else
    logPath = [param.runPath param.inFolder filesep 'log_pipeline_postproc.xlsx'];
    logt = readtable(logPath);
end

header = logt.Properties.VariableNames;

headerUpdate = {'Post_Laplacian', 'Post_LapMethod'};

    
parfor i = 1:size(fileList,1)
    
try
    suffixStack = [];
    
[fid,~] = fopen([savePath filesep 'errorFile.csv'], 'a+');

%% LOAD EEG DATA 
EEG = pop_loadset(fileList{i,2});


%% Apply Laplacian Re-referencing

EEG = laplacian_from_eeglab(EEG, param);
EEG = eeg_checkset(EEG);
suffixStack = [suffixStack '_lap'];


log_laplacian = 1;
log_lapMethod = param.lapMethod;

logEntry = {log_laplacian, log_lapMethod};

updateLog = cell2table(logEntry, 'VariableNames', headerUpdate);
writetable(updateLog, [savePath filesep 'tmpLog_' fileList{i,4} '_laplacian.xlsx']);


%% CREATE SAVEPATH
savename = [savePath filesep fileList{i,4} suffixStack];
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

            tempLogPath = [savePath filesep 'tmpLog_' fileList{iLog,4} '_laplacian.xlsx'];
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
    writetable(logtUpdate, [savePath filesep 'log_pipeline_laplacian.xlsx']);
end


end


function EEG = laplacian_from_eeglab(EEG, param)
% Applies Laplacian transform to EEG.data using FieldTrip
% and replaces EEG.data with the result, preserving other fields.

    % Make sure FieldTrip is initialized
    ft_defaults;

    % 1. Convert EEGLAB to FieldTrip
    data_ft = eeglab2fieldtrip(EEG, 'preprocessing', 'none');

    % 2. Prepare layout
    cfg_layout = [];
    cfg_layout.elec = data_ft.elec;
    layout = ft_prepare_layout(cfg_layout);

    % 3. Prepare neighbors
    cfg_neighb = [];
    cfg_neighb.method  = 'triangulation';
    cfg_neighb.layout  = layout;
    cfg_neighb.elec    = data_ft.elec;
    neighbours = ft_prepare_neighbours(cfg_neighb);

    % 4. Apply Laplacian
    cfg_lap = [];
    cfg_lap.method     = param.lapMethod;
    cfg_lap.neighbours = neighbours;
    lap_data = ft_scalpcurrentdensity(cfg_lap, data_ft);

    % 5. Replace EEG.data
    if isfield(lap_data, 'trial') && iscell(lap_data.trial)
        EEG.data = cat(3, lap_data.trial{:});  % Handle multiple trials
    else
        EEG.data = lap_data.trial;  % Continuous data
    end

    % Optional: Add a flag to EEG.etc to track this step
    if ~isfield(EEG, 'etc') || ~isstruct(EEG.etc)
        EEG.etc = struct();
    end
    EEG.etc.laplacian_applied = [param.lapMethod ' (FieldTrip)'];
end

