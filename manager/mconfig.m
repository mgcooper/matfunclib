function cfg = mconfig()
   %MCONFIG Configure MATLAB path environment variables.
   %
   %  CFG = MCONFIG() sets the family of path environment variables relative to
   %  the $HOME/MATLAB root and returns them in struct CFG.
   %
   % Description
   %
   %  mconfig sets the path family variables used by manager and matfunclib.
   %  It's called by startup.m so the variables are set at boot. Functions read
   %  the variables with mgetenv, which falls back to this function when a
   %  variable is unset.
   %
   %  Do not setenv these names elsewhere. Test fixtures are the exception: they
   %  save the caller's values, redefine paths to temp folders as needed (e.g.,
   %  MATLAB_DIRECTORY_PATH, MATLAB_PROJECT_PATH, MATLAB_TOOLBOX_PATH), and then
   %  restore the original ones as a teardown step.
   %
   %  Variables set, one per CFG field:
   %
   %     - MATLAB_HOME_PATH $HOME/MATLAB
   %     - MATLAB_PROJECT_PATH $HOME/MATLAB/projects
   %     - MATLAB_TOOLBOX_PATH $HOME/MATLAB/toolboxes
   %     - MATLAB_DIRECTORY_PATH $HOME/MATLAB/directory
   %     - MATLAB_FUNCTION_PATH $HOME/MATLAB/projects/matfunclib
   %     - MATLAB_TEMPLATE_PATH $HOME/MATLAB/projects/matfunclib/templates
   %     - MATLAB_TOOLBOX_TEMPLATE_PATH $HOME/MATLAB/projects/matfunclib/toolbox
   %     - MATLAB_FEX_PATH $HOME/MATLAB/projects/fexlib
   %
   %  MATLAB_DIRECTORY_PATH holds both manager registries: the toolbox registry
   %  (toolboxdirectory.csv) and the project registry (projectdirectory.mat).
   %  MATLAB_FEX_PATH holds the file-exchange function library (fexlib).
   %
   %  Note: no arguments block and no string types. Octave runs startup.m and
   %  cannot parse arguments blocks, and startup.m calls this before the rest of
   %  matfunclib is on the path, so it must run without matfunclib on path.
   %
   % Outputs
   %
   %  CFG - A struct with one field per variable above, holding the value set.
   %
   % See also: startup getenvall

   % Derive paths from the configured $HOME/MATLAB root. Error on empty $HOME
   % variable, otherwise every derived path would be relative to 'MATLAB/...'.
   if isempty(getenv('HOME'))
      error('matfunclib:manager:mconfig:emptyHome', ...
         'HOME is unset or empty; the path family cannot be derived.')
   end
   homepath = fullfile(getenv('HOME'), 'MATLAB');

   cfg.MATLAB_HOME_PATH = homepath;
   cfg.MATLAB_PROJECT_PATH = fullfile(homepath, 'projects');
   cfg.MATLAB_TOOLBOX_PATH = fullfile(homepath, 'toolboxes');
   cfg.MATLAB_DIRECTORY_PATH = fullfile(homepath, 'directory');
   cfg.MATLAB_FUNCTION_PATH = fullfile(homepath, 'projects', 'matfunclib');
   cfg.MATLAB_TEMPLATE_PATH = fullfile( ...
      cfg.MATLAB_FUNCTION_PATH, 'templates');
   cfg.MATLAB_TOOLBOX_TEMPLATE_PATH = fullfile( ...
      cfg.MATLAB_FUNCTION_PATH, 'toolbox');
   cfg.MATLAB_FEX_PATH = fullfile(homepath, 'projects', 'fexlib');

   % Export every variable. Do it before bootstrapfunctionpath, because
   % octaveignorepaths reads MATLAB_FUNCTION_PATH and MATLAB_FEX_PATH.
   names = fieldnames(cfg);
   for n = 1:numel(names)
      setenv(names{n}, cfg.(names{n}));
   end

   bootstrapfunctionpath(cfg.MATLAB_FUNCTION_PATH);
end
