function [pass, fileList, report] = atclv2_util_visArtifacts(~, fileList, param)

% Get file list and subject list for pre-processed files
fileList_pre = fileList(:,2);
subList_pre = cellfun(@(x) getRawFileName(x), fileList(:,4), 'UniformOutput', false);


% Get file list and subject list for post-processed files 
temp_post = dir(fullfile(param.postFolder, '**', '*.set'));

fileList_post = fullfile({temp_post.folder}, {temp_post.name})';
subList_post = cellfun(@(x) getRawFileName(x), {temp_post.name}, 'UniformOutput', false);

[subList_int, ind_pre, ind_post] = intersect(subList_pre, subList_post);

for iSub = 1:length(subList_int)

    EEG_pre = pop_loadset(fileList_pre{ind_pre(iSub)});
    EEG_post = pop_loadset(fileList_post{ind_post(iSub)});

    vis_artifacts(EEG_pre, EEG_post)

    keyboard

    close all
end