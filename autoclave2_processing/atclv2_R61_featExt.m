function [pass, fileList, report] = atclv2_testEEG_featExt(~, fileList, param)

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

fileListAll = [fileList(:,2), fileList(:,4), repmat({0}, size(fileList,1),1)];

% Find screened out recordings, and add to fileListAll
dir_screen = dir(fullfile(param.runPath, [param.inFolder '_screen'], '*.set'));

for iDir = 1:length(dir_screen)
    fileListAll = [fileListAll; {fullfile(dir_screen(iDir).folder, dir_screen(iDir).name), dir_screen(iDir).name, 1}];
end


%% INITIALIZE LOG VARIABLES
% Read the log Excel file as a table
% logPath = [param.runPath param.inFolder filesep 'log_pipeline_' param.markMethod '_Reject.xlsx'];
% logt = readtable(logPath);
%
% header = logt.Properties.VariableNames;


parfor i = 1:size(fileListAll,1)
    
    try
        suffixStack = [];
        
        % [fid,~] = fopen([savePath filesep 'errorFile.csv'], 'a+');
        
        %% LOAD EEG DATA
        EEG = pop_loadset(fileListAll{i,1});
        
        %% Do regular epoching
        %% Test for and rename boundaries
        
        if param.retainBound == 1
            % Rename any boundary events temporarily before doing pop_regepochs.
            % this prevents pop_regepochs from identifying and deleting them.
            try
                idx = find(strcmp('boundary', {EEG.event.type}));
                [EEG.event(idx).type] = deal('bound-temp');
            catch
                fprintf(['\nATCLV2_STEP_REGEP WARNING > param.retainBound was set to 1,',...
                    '/tbut no existing boundaries were found in this data.\n',...
                    '/tThis is only problematic if you expected your data to have boundaries.']);
                pause(1)
            end
        end
        
        
        %% Regularly epoch the data
        
        if param.regEpoch ~= 0
            EEG = eeg_regepochs(EEG,'recurrence',param.regEpoch,'limits',[0 param.regEpoch],'rmbase',NaN);
            % pretty sure that 'rmbase' 'nan' is necessary for some reason, I can't
            % remember why.
            EEG = pop_editeventvals( EEG, 'sort', {'epoch',0,'latency',0} ); % Re-sort events
            EEG = eeg_checkset(EEG, 'eventconsistency');
            
            suffixStack = [suffixStack, '_RegEP'];
        end
        
        %% Transform data by epoch
        
        segments_for_calcs = cell(1,EEG.trials);
        for iSeg = 1:EEG.trials
            segments_for_calcs(iSeg) = {EEG.data(:,:,iSeg)};
        end
        
        
        %% EXTRACT FEATURES
        
        filename = getRawFileName_proc(fileListAll{i,2}, 'HP');
        
        % Quantitative EEG
        % Amplitude-based calculations
        % Amplitude Parameters Matrices:
        % Row 1: Mean Amplitude
        % Row 2: Stdev Amplitude
        % Row 3: Skewness Amplitude
        % Row 4: Kurtosis Amplitude
        % Row 5: RMS Amplitude
        amplitude = amplitude_params_v2(segments_for_calcs);
        
        % Power spectral-based calculations
        power = power_params_v3(segments_for_calcs,EEG.srate);
        power_log = log10(power(1:5,:,:));
        
        
        % total_min_in_record = EEG.trials * EEG.pnts / (60*EEG.srate);
        %
        % total_min_kept =  size(laplacian_storage,1)*calculation_bin_ins/60;
        % total_min_reject = total_min_in_record - total_min_kept;

        % 1: Delta
        % 2: Theta
        % 3: Alpha
        % 4: Beta
        % 5: Gamma

                                                    % ratios mat guide:
        ratios_raw = [power(2,:,:)./power(1,:,:)    % 1. Theta/Delta (2/1)
            power(3,:,:)./power(1,:,:)              % 2. Alpha/Delta (3/1)
            power(4,:,:)./power(1,:,:)              % 3. Beta/Delta (4/1)
            power(5,:,:)./power(1,:,:)              % 4. Gamma/Delta (5/1)
            power(3,:,:)./power(2,:,:)              % 5. Alpha/Theta (3/2)
            power(4,:,:)./power(2,:,:)              % 6. Beta/Theta (4/2)
            power(5,:,:)./power(2,:,:)              % 7. Gamma/Theta (5/2)
            power(4,:,:)./power(3,:,:)              % 8. Beta/Alpha (4/3)
            power(5,:,:)./power(3,:,:)              % 9. Gamma/Alpha (5/3)
            power(5,:,:)./power(4,:,:)              % 10. Gamma/Beta (5/4)
            ];

                                                            % ratios mat guide:
        ratios_log = [power_log(2,:,:)./power_log(1,:,:)    % 1. Theta/Delta (2/1)
            power_log(3,:,:)./power_log(1,:,:)              % 2. Alpha/Delta (3/1)
            power_log(4,:,:)./power_log(1,:,:)              % 3. Beta/Delta (4/1)
            power_log(5,:,:)./power_log(1,:,:)              % 4. Gamma/Delta (5/1)
            power_log(3,:,:)./power_log(2,:,:)              % 5. Alpha/Theta (3/2)
            power_log(4,:,:)./power_log(2,:,:)              % 6. Beta/Theta (4/2)
            power_log(5,:,:)./power_log(2,:,:)              % 7. Gamma/Theta (5/2)
            power_log(4,:,:)./power_log(3,:,:)              % 8. Beta/Alpha (4/3)
            power_log(5,:,:)./power_log(3,:,:)              % 9. Gamma/Alpha (5/3)
            power_log(5,:,:)./power_log(4,:,:)              % 10. Gamma/Beta (5/4)
            ];

        global_params = [];

        for n = 1:size(amplitude,1)
            global_params = [global_params, median(amplitude(n,:,:),'all')];
        end
        for n = 1:size(power,1) - 1
            power_median = log10(median(power(n,:,:),'all'));
            global_params = [global_params, power_median];
        end

        global_params = [global_params, median(power(end,:,:),'all')];

        for n = 1:size(ratios_raw,1)
            global_params = [global_params, median(ratios_raw(n,:,:),'all')];
        end
        for n = 1:size(ratios_log,1)
            global_params = [global_params, median(ratios_log(n,:,:),'all')];
        end

        global_params2 = [{filename}, fileListAll(i,3) num2cell(global_params)];
        global_params_labels = ["filename" "screenOut" ...
            "mean_amp" "amp_std_dev" "amp_skewness" "amp_kurtosis" "amp_RMS" ...
            "delta" "theta" "alpha" "beta" "gamma" "1/f" ...
            "theta/delta" "alpha/delta" "beta/delta" "gamma/delta" ... 
            "alpha/theta" "beta/theta" "gamma/theta" ...
            "beta/alpha" "gamma/alpha" "gamma/beta"...
            "log_theta/delta" "log_alpha/delta" "log_beta/delta" "log_gamma/delta" ... 
            "log_alpha/theta" "log_beta/theta" "log_gamma/theta" ...
            "log_beta/alpha" "log_gamma/alpha" "log_gamma/beta"];
        
        global_params_t = cell2table(global_params2, 'VariableNames', global_params_labels);
        
        %% CREATE SAVEPATH
        savename = [savePath filesep 'temp_' filename '.csv'];
        writetable(global_params_t, savename)
        
        
    catch what
        
        %fprintf(fid, '%s\n', fileList{i,4});
        warning(['Error in the file ' fileListAll{i,1}]);
        
        %errorRec = [errorRec; {fileList{i,4}, what, what.message}];
    end
    
    %fclose(fid);
    
end


%% COMBINE LOG AND SAVE EXCEL FILE

output_t = table();

for iLog = 1:size(fileListAll,1)
    try
        tempFileName = getRawFileName_proc(fileListAll{iLog,2}, 'HP');
        tempLogPath = [savePath filesep 'temp_' tempFileName '.csv'];
        tempLogt = readtable(tempLogPath);
        
        if iLog == 1
            output_t = tempLogt;
        else
            output_t = [output_t; tempLogt];
        end
        
        delete(tempLogPath)
        
    catch what
    end
    
end

% output_t = addvars(output_t, scoreTable.TOTALR_MBA, scoreTable.TOTAL_CSS, scoreTable.Age, 'After', 'filename', 'NewVariableNames', scoreTable.Properties.VariableNames(2:end));

% Write to CSV file
writetable(output_t, [savePath filesep 'global_params.xlsx']);


end
