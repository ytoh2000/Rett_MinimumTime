function [pass, fileList, report] = atclv2_testEEG_featExtComp(~, fileList, param)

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

fileList_copy = fileList;

%% Read original feature extraction file
feat_original = readtable("Z:\Yongtaek\R61_TestEEG_original\Rett\global_params_original.csv");

subList_original = cellfun(@(x) x(1:7), feat_original.filename, 'UniformOutput', false);

%% Select baseline subjects from file list
subList_baseline = cell2mat(cellfun(@(x) contains(x, {'baseline', 'UNKNOWN'}), fileList(:,4), 'UniformOutput', false));

fileList = fileList(subList_baseline,:);

subList_new = cellfun(@(x) x(5:11), fileList(:,4), 'UniformOutput', false);

fileList = fileList(ismember(subList_new, subList_original),:);

%%

% chanNum = cellfun(@(x) str2num(x(2:end)), param.chanSel(:,1), 'UniformOutput', false);
% [~, chanSel_sort] = sort(cell2mat(chanNum));
% param.chanSel = param.chanSel(chanSel_sort,:);

%% INITIALIZE LOG VARIABLES
    
for i = 1:size(fileList,1)
    
    try
        suffixStack = [];
        
        % [fid,~] = fopen([savePath filesep 'errorFile.csv'], 'a+');
        
        %% LOAD EEG DATA
        EEG = pop_loadset(fileList{i,2});
        
        % %% Downsample channels
        % 
        % chanSel_EGI = param.chanSel(:,1);
        % chanSel_1020 = param.chanSel(:,2);
        % 
        % EEG = pop_select(EEG, 'channel', chanSel_EGI);
        % 
        % for iCh = 1:EEG.nbchan
        %     EEG.chanlocs(iCh).labels = chanSel_1020{iCh};
        % end

        % %% Apply Laplacian Re-referencing
        % 
        % % T3 -> T7
        % % T4 -> T8
        % % T5 -> P7
        % % T6 -> P8
        % 
        % EEG = pop_select(EEG, 'channel', {'C3', 'C4', 'O1', 'O2', 'Cz',...
        %                                 'F3', 'F4', 'F7', 'F8', 'Fz',...
        %                                 'Fp1', 'Fp2', 'P3', 'P4', 'Pz',...
        %                                 'T7', 'T8', 'P7', 'P8'});
        % 
        % %% Define channels
        % 
        % chanNames = {EEG.chanlocs.labels};
        % 
        % for iChan = 1:EEG.nbchan
        %     eval([chanNames{iChan} '=EEG.data(find(strcmp({EEG.chanlocs.labels}, ' '''' chanNames{iChan} '''' ')),:);']);
        % end
        % 
        % 
        % %% Laplacian Routine
        % 
        % Fp1lap=(((2.*Fp2)+F3+(2.*F7))/5)-Fp1;   %Fp1lap=(((2.*Fp2)+F3+(2.*F7))/5)-Fp1;  
        % F3lap=((F7+Fp1+Fz+C3)/4)-F3;            %F3lap=((F7+Fp1+Fz+C3)/4)-F3;
        % C3lap=((T7+F3+Cz+P3)/4)-C3;             %C3lap=((T3+F3+Cz+P3)/4)-C3; (T3 -> T7)
        % P3lap=((C3+Pz+O2+P7)/4)-P3;             %P3lap=((C3+Pz+O2+T5)/4)-P3; (T5 -> P7)
        % F7lap=(((2.*Fp1)+F3+(2.*T7))/5)-F7;     %F7lap=(((2.*Fp1)+F3+(2.*T3))/5)-F7; (T3 -> T7)
        % T7lap=(((2.*F7)+C3+(2.*P7))/5)-T7;      %T3lap=(((2.*F7)+C3+(2.*T5))/5)-T3; (T5 -> P7, T3 -> T7)
        % P7lap=(((2.*T7)+P3+(2.*O1))/5)-P7;      %T5lap=(((2.*T3)+P3+(2.*O1))/5)-T5; (T3 -> T7, T5 -> P7)
        % O1lap=((P3+(2.*O2)+(2.*P7))/5)-O1;      %O1lap=((P3+(2.*O2)+(2.*T5))/5)-O1; (T5 -> P7)
        % Fp2lap=(((2.*F8)+F4+(2.*Fp1))/5)-Fp2;   %Fp2lap=(((2.*F8)+F4+(2.*Fp1))/5)-Fp2;
        % F4lap=((Fp2+F8+C4+Fz)/4)-F4;            %F4lap=((Fp2+F8+C4+Fz)/4)-F4;
        % C4lap=((F4+T8+P4+Cz)/4)-C4;             %C4lap=((F4+T4+P4+Cz)/4)-C4; (T4 -> T8)
        % P4lap=((C4+P8+O2+Pz)/4)-P4;             %P4lap=((C4+T6+O2+Pz)/4)-P4; (T6 -> P8)
        % F8lap=(((2.*Fp2)+(2.*T8)+F4)/5)-F8;     %F8lap=(((2.*Fp2)+(2.*T4)+F4)/5)-F8; (T4 -> T8)
        % T8lap=(((2.*F8)+(2.*P8)+C4)/5)-T8;      %T4lap=(((2.*F8)+(2.*T6)+C4)/5)-T4; (T6 -> P8, T4 -> T8)
        % P8lap=(((2.*T8)+(2.*O2)+P4)/5)-P8;      %T6lap=(((2.*T4)+(2.*O2)+P4)/5)-T6; (T4 -> T8, T6 -> P8)
        % O2lap=((P4+(2.*P8)+(2.*O1))/5)-O2;      %O2lap=((P4+(2.*T6)+(2.*O1))/5)-O2; (T6 -> P8)
        % Fzlap=((Fp2+F4+Cz+F3+Fp1)/5)-Fz;        %Fzlap=((Fp2+F4+Cz+F3+Fp1)/5)-Fz;
        % Czlap=((Fz+C4+Pz+C3)/4)-Cz;             %Czlap=((Fz+C4+Pz+C3)/4)-Cz;
        % Pzlap=((Cz+P4+O2+O1+P3)/5)-Pz;          %Pzlap=((Cz+P4+O2+O1+P3)/5)-Pz;
        % 
        % % store back into one matrix
        % for jChan = 1:EEG.nbchan
        %     tempChanName = EEG.chanlocs(jChan).labels;
        %     dataIdx = find(strcmp(tempChanName, {EEG.chanlocs.labels}));
        %     eval(['EEG.data(' num2str(dataIdx) ',:) = ' tempChanName 'lap;']);
        % end
        % 
        % % Change channel name for direct comparison with legacy pipeline
        % % T3 -> T7
        % % T4 -> T8
        % % T5 -> P7
        % % T6 -> P8
        % changePair = {'T7', 'T3';
        %               'T8', 'T4';
        %               'P7', 'T5';
        %               'P8', 'T6'};
        % 
        % for kChan = 1:size(changePair,1)
        %     pairIdx = find(strcmp(changePair{kChan,1}, {EEG.chanlocs.labels}));
        %     EEG.chanlocs(pairIdx).labels = changePair{kChan,2};
        % end
        % 
        % suffixStack = [suffixStack, '_Lap'];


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
        
        filename = getRawFileName_proc(fileList{i,4}, 'HP');
        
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

        global_params2 = [{filename}, num2cell(global_params)];
        global_params_labels = ["filename"  ...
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
        warning(['Error in the file ' fileList{i,4}]);
        
        %errorRec = [errorRec; {fileList{i,4}, what, what.message}];
    end
    
    %fclose(fid);
    
end

%% COMBINE LOG AND SAVE EXCEL FILE

if isempty(fileList)
    warning('All files have been processed in the previous run!')
else
    
    output_t = table();
    
    for iLog = 1:size(fileList,1)
        try
            tempFileName = getRawFileName_proc(fileList{iLog,4}, 'HP');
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

end

