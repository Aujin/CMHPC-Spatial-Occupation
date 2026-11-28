function clear_generated_files(folder, patterns)
% Delete only matching files directly inside the selected output folder.
if ~isfolder(folder)
    mkdir(folder);
end
for k = 1:numel(patterns)
    matches = dir(fullfile(folder, patterns{k}));
    files = matches(~[matches.isdir]);
    for i = 1:numel(files)
        path = fullfile(files(i).folder, files(i).name);
        delete(path);
        assert(~isfile(path), 'Could not clear generated file: %s', path);
    end
end
end
