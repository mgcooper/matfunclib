function [success, destination] = mkproject(projectname, varargin)
   %MKPROJECT Make a new project in MATLAB_PROJECT_PATH.
   %
   %  mkproject(projectname)
   %  success = mkproject(projectname)
   %  success = mkproject(projectname, 'maketoolbox', true)
   %  [success, destination] = mkproject(projectname, 'maketoolbox', true)
   %  success = addproject(projectname, 'setfiles', true)
   %  success = addproject(projectname, 'setactive', true)
   %  success = addproject(projectname, 'createMatlabProject', false)
   %
   % Description
   %
   %  MKPROJECT(PROJECT_NAME) creates the MATLAB_PROJECT_PATH/PROJECT_NAME
   %  folder if it does not exist, and adds PROJECT_NAME to the project
   %  directory. If the folder already exists, an option to add the folder to
   %  the project directory is presented.
   %
   %  MKPROJECT(PROJECT_NAME, 'MAKETOOLBOX', TRUE) also copies the toolbox
   %  template into the new project folder.
   %  For a nonempty existing project, the copy stays in a separate child
   %  folder. Namespace work uses that folder. No project registration or
   %  MATLAB Project creation follows; merge the returned copy deliberately.
   %
   %  MKPROJECT(PROJECT_NAME, 'SETFILES', TRUE) also sets the activefiles
   %  property in the project directory list to the files open in the Matlab
   %  Editor.
   %
   %  MKPROJECT(PROJECT_NAME, 'SETACTIVE', TRUE) also sets the activeproject
   %  property TRUE in the project directory.
   %
   %  MKPROJECT(PROJECT_NAME, 'CREATEMATLABPROJECT', FALSE) does not create a
   %  MATLAB project (.prj file and resources/ directory). The default behavior
   %  is TRUE (creates a MATLAB project).
   %
   % Inputs
   %
   %  PROJECT_NAME - (required) scalar text indicating the name of the new
   %  project folder.
   %
   %  MAKETOOLBOX - (optional, name-value) logical scalar to control whether the
   %  toolbox template is copied into the new project folder.
   %
   %  SETFILES - (optional, name-value) logical scalar to control whether the
   %  ACTIVEFILES property (in the project directory) for the new project is set
   %  to the files currently open in the Matlab Editor.
   %
   %  SETACTIVE - (optional, name-value) logical scalar to control whether the
   %  ACTIVEPROJECT property (in the project directory) is set to TRUE for the
   %  new project (make the new project the active project).
   %
   % Outputs
   %  SUCCESS - a struct containing flags indicating if each operation was
   %  successful. Use these to debug why project creation failed.
   %  DESTINATION - The project folder or the separate safe-copy folder.
   %
   % Matt Cooper, 21-Mar-2023, https://github.com/mgcooper
   %
   % See also: copytoolboxtemplate

   % parse inputs
   [projectname, opts] = parseinputs(projectname, mfilename, varargin{:});

   % A toolbox folder name also becomes a package identifier. Validate it
   % before making folders; ordinary projects need no package-name restriction.
   if opts.maketoolbox && ~isvarname(projectname)
      error('matfunclib:mkproject:invalidNamespace', ...
         'A toolbox project name must be one MATLAB identifier: %s', projectname);
   end

   % Full path to project
   projectpath = fullfile(mgetenv('MATLAB_PROJECT_PATH'), projectname);
   destination = projectpath;

   % Flags to proceed with making the new project or not.
   %
   %  make_project_flag: make a new project (add it to the directory)
   %  make_folder_flag: make the new project folder
   %  add_existing_flag: add an existing project folder to the directory

   make_folder_flag = false;
   make_project_flag = false;
   add_existing_flag = false;

   % Keep every phase flag present, including when copying or rewriting fails.
   % Namespace flags remain false until their phase succeeds or is not requested.
   success = struct('makefolder', true, 'copytoolbox', true, ...
      'replaceprefix', false, 'movenamespace', false, 'snapshot', true);

   % >>>> NOTE: NO SIDE EFFECTS BETWEEN HERE AND NEXT >>>>

   % Determine if the requested project should be made
   PROJECT_FOLDER_EXISTS = isfolder(projectpath);
   PROJECT_PARENT_EXISTS = isfolder(fileparts(projectpath));

   if PROJECT_FOLDER_EXISTS

      % Ask to add it to the directory and determine if it's empty.
      [PROJECT_FOLDER_NOTEMPTY, ...
         add_existing_flag] = checkProjectPath(projectpath);

   else
      % The project folder does not exist. If the parent folder exists
      % (which should be MATLAB_PROJECT_PATH), set make_project_flag
      % and make_folder_flag true, since the project folder does not exist.
      % Also set PROJECT_FOLDER_NOTEMPTY false since it doesn't exist.
      PROJECT_FOLDER_NOTEMPTY = false;

      if PROJECT_PARENT_EXISTS

         make_project_flag = true;
         make_folder_flag = true;
      else
         error('project parent folder does not exist: %s', ...
            fileparts(projectpath));
      end
   end

   % >>>> NOTE: SIDE EFFECTS BEGIN HERE

   if make_project_flag || add_existing_flag

      % Make a new project or add an existing one to the directory. In either
      % case, the toolbox template can be safely copied to the project folder.

      if make_folder_flag

         status = mkdir(projectpath);

         % If mkdir successful, status == 1 (opposite of system)
         success.makefolder = status == 1;
      end

      % Copy the toolbox template. Do it safely if PROJECT_FOLDER_NOTEMPTY.
      if opts.maketoolbox

         [success, destination] = copyTemplateToProject(projectpath, ...
            projectname, PROJECT_FOLDER_NOTEMPTY, success);

         % Safe adoption stops at the staged copy. Registration and Project
         % imports would change the existing project before a deliberate merge.
         if PROJECT_FOLDER_NOTEMPTY && ~strcmp(destination, projectpath)
            return
         end

      else
         % Set the toolbox-related success flags true, otherwise the success
         % checks later will fail and issue a warning/exit
         success.replaceprefix = true;
         success.movenamespace = true;
      end

      % If there were no failures, add the new project to the directory.
      addProjectToDirectory(projectname, success, opts);
   end

   if (make_project_flag || add_existing_flag) ...
         && all(structfun(@(flag) flag, success)) && opts.createMatlabProject
      % WARNING: If the createMatlabProject function signature changes, this
      % needs to be updated!
      createMatlabProject(projectpath, projectName=projectname, ...
         addProjectFiles=true, addProjectFolders=true, addChildFiles=true, ...
         ignoredSubFolders="sandbox")
   end

   if ~nargout
      clearvars
   end
end

%% Local Functions

function [FOLDER_NOTEMPTY, add_existing_flag] = checkProjectPath(projectpath)

   % This means projectpath exists. Include hidden files when checking if it
   % is empty, then prompt before adding it to the project directory.

   contents = dir(projectpath);
   FOLDER_NOTEMPTY = any(~ismember({contents.name}, {'.', '..'}));

   msg = sprintf(['\nproject folder exists in %s,\n' ...
      'press ''y'' to add the project to the project directory or ' ...
      'any other key to exit\n'], ...
      projectpath);

   str = input(msg, 's');

   % add the existing project to the project directory
   add_existing_flag = strcmp(str, 'y');
end

function [success, destination] = copyTemplateToProject( ...
      projectpath, projectname, PROJECT_FOLDER_NOTEMPTY, success)
   %COPYTEMPLATETOPROJECT Transform only the destination selected by the copy.

   % A requested toolbox is usable only after its local snapshot is recorded.
   success.snapshot = false;
   copyinfo = copytoolboxtemplate(projectpath, ...
      'safecopy', PROJECT_FOLDER_NOTEMPTY);

   success.copytoolbox = copyinfo.WAS_COPIED;
   destination = copyinfo.PROJECT_FOLDER_PATH;

   % Check the folder move before rewriting bytes, so a collision changes none.
   old_tbxpath = fullfile(destination, 'toolbox', '+tbx');
   new_tbxpath = fullfile(destination, 'toolbox', ['+' projectname]);
   if ~isfolder(old_tbxpath) || ...
         (~strcmp(old_tbxpath, new_tbxpath) && exist(new_tbxpath, 'file'))
      error('matfunclib:mkproject:namespaceDestination', ...
         'Expected +tbx and an unused destination namespace in %s.', destination);
   end

   % Move first so a failed move cannot leave rewritten calls in +tbx.
   moved = ~strcmp(old_tbxpath, new_tbxpath);
   if moved
      [status, message] = movefile(old_tbxpath, new_tbxpath);
      if ~status
         warning('matfunclib:mkproject:namespaceMoveFailed', '%s', message);
         return
      end
   end

   % Try to replace the +tbx prefix with +<toolbox_name>.
   try
      tbx.internal.replacePackagePrefix(destination, ...
         'tbx', projectname, false);
      success.replaceprefix = true;
   catch e
      % Missing dependencies are actionable errors. Other rewrite failures
      % retain false flags and prevent project registration. The helper restores
      % rewritten bytes; restore this call's folder move before reporting failure.
      if moved
         try
            movefile(new_tbxpath, old_tbxpath);
         catch restoreFailure
            e = addCause(e, restoreFailure);
            rethrow(e)
         end
      end
      if strcmp(e.identifier, 'MATLAB:UndefinedFunction')
         rethrow(e)
      end
      warning('matfunclib:mkproject:prefixReplacementFailed', '%s', e.message);
      return
   end

   % Both the +tbx folder move and the reference rewrite have completed.
   success.movenamespace = true;

   % Stamp from the executing maintained checkout, before any registration.
   % Missing metadata or mismatched source bytes must remain actionable errors.
   sourceRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
   snapshot = toolingsnapshot('stamp', destination, ...
      SourceRoot=sourceRoot, Namespace=projectname);
   success.snapshot = snapshot.success;
   if ~success.snapshot
      error('matfunclib:mkproject:snapshotFailed', ...
         'Tooling snapshot validation failed in %s.', destination);
   end
end

function addProjectToDirectory(projectname, success, opts)

   if all(structfun(@(flag) flag, success))

      addproject(projectname, ...
         'setfiles', opts.setfiles, 'setactive', opts.setactive);
   else
      % Something failed.

      % TODO: Undo what was done. For now, issue a warning and don't add the
      % project otherwise it needs to be undone.
      warning( ...
         ['Project creation failed on one or more steps. Not updating the ' ...
         'project directory. Suggest examining the SUCCESS flags and/or ' ...
         'manually deleting new project folders if they were created.'])
   end

   % Toolbox-related warnings
   if opts.maketoolbox
      if success.replaceprefix
         warning( ...
            ['Template prefix +tbx was replaced with +%s in toolbox files. ' ...
            'This feature is experimental. Suggest checking the codebase ' ...
            'and/or running tests before developing the toolbox further.'], ...
            projectname)
      else
         warning( ...
            ['Attempt to replace template prefix +tbx with +%s in toolbox ' ...
            'files failed. This feature is experimental. Suggest replacing ' ...
            'the prefix manually and/or issuing a bug report.'], ...
            projectname)
      end
   end
end
%% input parsing
function [projectname, opts] = parseinputs(projectname, funcname, varargin)

   parser = inputParser;
   parser.FunctionName = funcname;
   parser.addRequired('projectname', @isscalartext);
   parser.addParameter('setfiles', false, @islogicalscalar);
   parser.addParameter('setactive', false, @islogicalscalar);
   parser.addParameter('maketoolbox', false, @islogicalscalar);
   parser.addParameter('createMatlabProject', true, @islogicalscalar);
   parser.parse(projectname,varargin{:});

   opts = parser.Results;
   projectname = char(parser.Results.projectname);
end
