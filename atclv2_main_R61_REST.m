% =====================================
% ============ Autoclave2 =============
% =====================================

% Version: Rett Minimum Time Study

% Author: Yongtaek Oh Ph.D., Department of Pediatrics, Children's Hospital of Philadelphia
% Based on Brian Erickson's Autoclave

% Fully automatic pipeline based on Makoto Miyakoshi (UCSD)'s recommendation
% (https://sccn.ucsd.edu/wiki/Makoto's_preprocessing_pipeline) on processing order

% Developed under Matlab R2023a and EEGLAB 2024.2


%% Dev note


%% README!!!!

% 1. Your project folder should be structured in the following hierarchy:
%    - Project Folder
%      * R61_REST
%        L Step folder (e.g. R61Rest_a_raw)
            L Subject Folder (e.g. 6101-01)
                L File (e.g. sub-6101-01_ses-BASELINE_task-REST_eeg.set)
%      * utilities (The name 'utilities' is hard-coded, so use the exact name)
 
% 2. Create 'utilities' folder in your project folder if not present
%
% 3. Set your project folder as working directory
%
% 4. You should have EEGLAB
%    - Download EEGLAB: https://sccn.ucsd.edu/eeglab/download.php
%
% 5. Run EEGLAB by typing 'eeglab' in the command window, and click File -> Manage EEGLAB extensions
%
% 6. Add the following EEGLAB extensions:
%    - Appropriate import tool (e.g. Neuroscanio for Neuroscan files)
%    - NEAR_ChannelReject
%    - clean_rawdata (available by default in recent EEGLAB versions)
%    - ICLabel  (available by default in recent EEGLAB versions)
%    - scd
%
% 7. Change the setting to use double precision (not necessary for EEGLAB
%    version 2024)
%    - File -> Memory and other Options -> First checkbox under "Memory Options"
%
% 8. Now it's good to go!!


%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% IMPORT, FILTER, AND AVERAGE REFERENCE

param.rename = {'F10', 1; 'AF8', 2; 'AF4', 3; 'F2', 4; 
           'FCz', 6; 'Fp2', 9; 'Fz', 11; 'FC1', 13;
           'FPz', 15; 'AFz', 16; 'F1', 19; 'Fp1', 22; 
           'AF3', 23; 'F3', 24; 'AF7', 26; 'F5', 27; 'FC5', 28; 
           'FC3', 29; 'C1', 30; 'F9', 32; 'F7', 33; 
           'FT7', 34; 'C3', 36; 'CP1', 37; 'FT9', 38; 
           'C5', 41; 'CP3', 42; 'T9', 44; 'T7', 45; 
           'Tp7', 46; 'CP5', 47; 'P5', 51; 'P3', 52; 
           'CPz', 55; 'TP9', 57; 'P7', 58; 'P1', 60; 
           'Pz', 62; 'P9', 64; 'PO7', 65; 'PO3', 67; 'O1', 70; 'POz', 72; 
           'Oz', 75; 'PO4', 77; 'O2', 83; 'P2', 85; 
           'CP2', 87; 'PO8', 90; 'P4', 92; 'CP4', 93; 'P10', 95; 'P8', 96; 
           'P6', 97; 'CP6', 98; 'TP10', 100; 'TP8', 102; 'C6', 103; 
           'C4', 104; 'C2', 105; 'T8', 108;
           'FC4', 111; 'FC2', 112; 'T10', 114; 'FT8', 116; 
           'FC6', 117;  'FT10', 121; 'F8', 122; 'F6', 123; 
           'F4', 124; 'Cz', 129};

param.inFolder = 'R61REST_a_raw_';
param.outFolder = 'R61REST_b_prep_filt';
param.fileType = ['*' filesep '*.set']; % file extension to look for

param.projName = 'R61TEST_71';

param.locutoff = 1; % Hz Cutoff for high-pass filter
param.hicutoff = 80;  % Hz Cutoff for low-pass filter
param.notch = 60;

%param.unused = {'E17', 'E125', 'E126', 'E127', 'E128', 'ECG'};

param.resampleRate = 500; % Sampling frequency to downsample
param.reref = 'average';

funct = {@atclv2_R61_preprocFilt}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',1,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% PERFORM BAD CHANNEL REJECTION USING LOF METHOD

param.inFolder = 'R61REST_b_prep_filt';
param.outFolder = 'R61REST_c_prep_LOF';
param.fileType = '*.set'; % file extension to look for

param.LOFflatLine = 5;
param.LOFthresh = 2.5;
param.LOFadapt = 10;

funct = {@atclv2_R61_preprocLOF}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',1,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% TEMPORARY - PERFORM BAD CHANNEL REJECTION USING CLEAN_RAWDATA

param.inFolder = 'R61REST_b_prep_filt';
param.outFolder = 'R61REST_c_prep_CR';
param.fileType = '*.set'; % file extension to look for

param.flatChan = 5;
param.chanCr = 0.85;
param.asrSD = 'off';
param.winCr = 'off';

funct = {@atclv2_R61_preprocASR_bcrTest}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',1,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% APPLY CLEAN_RAWDATA (ASR)

param.inFolder = 'R61REST_c_prep_LOF';
param.outFolder = 'R61REST_d_prep_ASR';
param.fileType = '*.set'; % file extension to look for

param.asrSD = 25;
param.winCr = 0.25;

param.windowLen = [];
param.refWndLen = [];
param.refMaxBC = [];

funct = {@atclv2_R61_preprocASR}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',1,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% POST-ASR processing, ICA

param.inFolder = 'R61REST_d_prep_ASR';
param.outFolder = 'R61REST_e_ICA';
param.fileType = '*.set'; % file extension to look for.

funct = {@atclv2_R61_postASRICA}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',0,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% Label artifactual components

param.markMethod = 'ICLabel'; %'ADJUST' or 'ICLabel'

param.inFolder = 'R61REST_e_ICA';
param.outFolder = 'R61REST_f_markComps_ICA_ICLabel';
param.fileType = '*.set'; % file extension to look for.

% ICLabel parameters
%                     Min Max
param.rejThreshold = [0   0;    %Brain
                    0.75 1;    %Muscle
                    0.75  1;    %Eye
                    0  0;    %Heart
                    0  0;    %Line noise
                    0  0;    %Channel noise
                    0 0];   %Other

param.artSumThresh = 1;

funct = {@atclv2_R61_ICMarkComps}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',0,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% Reject marked ICs

param.inFolder = 'R61REST_f_markComps_ICA_ICLabel';
param.outFolder = 'R61REST_g_rejComps_ICA_ICLabel';
param.fileType = '*.set'; % file extension to look for.

param.artSumThresh = 1;
param.markMethod = 'ICLabel';

funct = {@atclv2_R61_ICLabelReject}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',0,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% Post-processing and Regular Epoching

param.inFolder = 'R61REST_g_rejComps_ICA_ICLabel';
param.outFolder = 'R61REST_h_postproc_ICA_ICLabel';
param.fileType = '*.set'; % file extension to look for.

param.hicutoff = 50;
param.winCr = 'off';
param.rotateNosedir = 1;

funct = {@atclv2_R61_postproc}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',0,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% Apply Hjorth Laplacian

param.inFolder = 'R61REST_h_postproc_ICA_ICLabel';
param.outFolder = 'R61REST_i_postproc_lap';
param.fileType = '*.set'; % file extension to look for.

param.lapMethod = 'hjorth';

funct = {@atclv2_R61_laplacian}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',0,'vol',1,'global',1);
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

% %% Feature extraction - for feature comparison with original cleaning
%
% param.inFolder = 'R61REST_i_postproc_lap';
% param.outFolder = 'R61REST_z_featComp';
% param.fileType = '*.set'; % file extension to look for.
% 
% % param.chanSel = {'E22', 'Fp1';
% %                 'E9', 'Fp2';
% %                  'E33', 'F7';
% %                  'E24', 'F3';
% %                  'E11', 'Fz';
% %                  'E124', 'F4';
% %                  'E122', 'F8';
% %                  'E44', 'T9';
% %                  'E40', 'T7';
% %                  'E41', 'C5';
% %                  'E36', 'C3';
% %                  'E30', 'C1';
% %                  'E105', 'C2';
% %                  'E104', 'C4';
% %                  'E103', 'C6';
% %                  'E109', 'T8';
% %                  'E114', 'T10';
% %                  'E52', 'P5';
% %                  'E61', 'P1';
% %                  'E62', 'Pz';
% %                  'E78', 'P2';
% %                  'E92', 'P6';
% %                  'E59', 'P7';
% %                  'E60', 'P3';
% %                  'E85', 'P4';
% %                  'E91', 'P8';
% %                  'E70', 'O1';
% %                  'E75', 'Oz';
% %                  'E83', 'O2'};
% 
% param.regEpoch = 4; % 0 if no epoching, or number of seconds to epoch
% param.retainBound = 0;
% 
% funct = {@atclv2_R61_featExtComp}; % cell of @functionHandles
% fullReport = atclv2_masterSelector(param,funct,...
%     'auto',1,'save',0,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% Feature extraction

param.inFolder = 'R61REST_i_postproc_lap';
param.outFolder = 'R61REST_j_featExt_lap';
param.fileType = '*.set'; % file extension to look for.

param.regEpoch = 4; % 0 if no epoching, or number of seconds to epoch
param.retainBound = 0;

funct = {@atclv2_R61_featExt}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',0,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% Screen

param.inFolder = 'R61REST_h_postproc_ICA_ICLabel';
param.outFolder = [param.inFolder '_screen'];
param.fileType = '*.set'; % file extension to look for.

param.sd = 3;
param.rejPercent = 0.5; % Reject if less than this percentage of data remains

funct = {@atclv2_R61_screen}; % cell of @functionHandles
fullReport = atclv2_masterSelector(param,funct,...
    'auto',1,'save',0,'vol',1,'global',1);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

% Use stability_featExt.m to do feature extraction