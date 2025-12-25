function response = atclv2_util_checkInput(prompt,allowed,allowedLen,warning)
while ~exist('flag','var')
    global EEG
    response = input(prompt,'s');
    if length(response)>allowedLen || ~ismember(response,allowed);
        fprintf(warning)
        continue
    else
        flag = [];
    end
end
end