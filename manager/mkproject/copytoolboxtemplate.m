function msg = copytoolboxtemplate(projectname, opts)
   %COPYTOOLBOXTEMPLATE Copy toolbox template to a project folder.
   %
   %  Bare names resolve below MATLAB_PROJECT_PATH. Full paths select their
   %  own destination. MSG.PROJECT_FOLDER_PATH is the actual copy destination.
   %  With safecopy=true, a nonempty destination receives a separate child
   %  folder for a later deliberate merge. safecopy takes precedence over
   %  forcecopy. forcecopy permits overwriting template files in an existing
   %  destination; it preserves the destination sandbox and Project state.
   %
   % See also: mkproject

   arguments
      projectname (1, :) char
      opts.safecopy (1, 1) logical = false
      opts.forcecopy (1, 1) logical = false
   end

   % Resolve the source before selecting a destination or copying files.
   template = mgetenv('MATLAB_TOOLBOX_TEMPLATE_PATH');
   if isempty(template)
      error('custom:copytoolboxtemplate:toolboxTemplatePathUndefined', ...
         'set MATLAB_TOOLBOX_TEMPLATE_PATH environment variable');
   end
   [found, info] = fileattrib(template);
   if ~found || ~info.directory
      error('custom:copytoolboxtemplate:templateMissing', ...
         'Toolbox template folder does not exist: %s', template);
   end
   template = canonicalFolder(info.Name);

   % Generated Project state cannot be separated after merging into a project.
   % Refuse root .prj files and resources/. The historical ToolboxTemplate.prj
   % stub is exempt and excluded from the copy; Projects are generated locally.
   sourcePrj = dir(fullfile(template, '*.prj'));
   sourcePrj = sourcePrj(~strcmp({sourcePrj.name}, 'ToolboxTemplate.prj'));
   if isfolder(fullfile(template, 'resources')) || ~isempty(sourcePrj)
      error('custom:copytoolboxtemplate:templateContainsProjectState', ...
         ['The toolbox template at %s contains generated MATLAB Project ' ...
         'state (a root .prj or resources/). Remove it from the template ' ...
         'before copying; Projects are generated per project.'], template);
   end

   % Resolve names and explicit paths through the same destination checks.
   destination = projectname;
   if isempty(fileparts(destination))
      destination = fullfile(mgetenv('MATLAB_PROJECT_PATH'), destination);
   end
   existed = isfolder(destination);
   [parent, name, ext] = fileparts(destination);
   [found, info] = fileattrib(parent);
   if ~found || ~info.directory
      error('custom:copytoolboxtemplate:parentMissing', ...
         'Project parent folder does not exist: %s', parent);
   end
   destination = fullfile(canonicalFolder(info.Name), [name ext]);
   if existed
      [~, info] = fileattrib(destination);
      destination = canonicalFolder(info.Name);
   end

   % Neither copying into the source nor copying over its parent is safe.
   if strcmp(template, destination) ...
         || startsWith(destination, [template filesep]) ...
         || startsWith(template, [destination filesep])
      error('custom:copytoolboxtemplate:overlappingPaths', ...
         'Template and destination folders must not overlap.');
   end

   % Existing nonempty folders require explicit force or a separate safe copy.
   % Hidden files also belong to the existing project.
   contents = dir(destination);
   if existed && any(~ismember({contents.name}, {'.', '..'}))
      if opts.safecopy
         destination = tempfile(destination);
         warning('custom:copytoolboxtemplate:stagedCopy', ...
            'Performing safe copy of toolbox template to temp path:\n %s', ...
            destination);
      elseif ~opts.forcecopy
         error('custom:copytoolboxtemplate:destinationNotEmpty', ...
            'project %s exists and is not empty, aborting', projectname);
      end
   end

   % Exclude scratch files before copying. Removing destination sandbox files
   % afterward would delete existing work, even when forcecopy was requested.
   % Copy the portable ignore policy, but exclude other hidden source state.
   entries = dir(template);
   names = {entries.name};
   keep = ~startsWith(names, '.') | strcmp(names, '.gitignore');
   entries = entries(keep & ...
      ~ismember(names, {'sandbox', 'ToolboxTemplate.prj'}));
   created = ~isfolder(destination);
   try
      if created
         mkdir(destination)
      end
      for k = 1:numel(entries)
         copyfile(fullfile(template, entries(k).name), ...
            fullfile(destination, entries(k).name));
      end
      % A new empty sandbox supports development without copying template WIP.
      if ~isfolder(fullfile(destination, 'sandbox'))
         mkdir(fullfile(destination, 'sandbox'))
      end
   catch exception
      % Only this call's new destination can be removed after a failed copy.
      if created && isfolder(destination)
         rmdir(destination, 's');
      end
      rethrow(exception)
   end

   % Return the selected destination so later phases cannot touch another root.
   msg = struct('WAS_COPIED', true, 'PROJECT_FOLDER_EXISTS', existed, ...
      'PROJECT_FOLDER_PATH', destination);
end

function folder = canonicalFolder(folder)
   %CANONICALFOLDER Resolve aliases before comparing source and destination.
   arguments
      folder (1, :) char
   end
   if usejava('jvm')
      file = java.io.File(folder);
      folder = char(file.getCanonicalPath());
   elseif exist('canonicalize_file_name', 'builtin')
      folder = canonicalize_file_name(folder);
   else
      error('custom:copytoolboxtemplate:canonicalPathUnavailable', ...
         'Copying requires JVM support or Octave canonicalize_file_name.');
   end
end
