function deactivate(name, varargin)
   %DEACTIVATE Release a direct availability reason without changing workon.
   %
   % deactivate(NAME, 'asproject', true) selects the project registry.
   % Other direct, dependency, working and native owners remain available.
   % Pre-session paths are never removable merely because they are registered.
   % See also: activate, workoff

   % Release from the registry the caller selected during acquisition.
   % Repair the existing sibling-library bootstrap without reconfiguring work.
   bootstrapfunctionpath();

   parser = inputParser;
   parser.addRequired('name', @isscalartext);
   parser.addParameter('asproject', false, @islogicalscalar);
   parser.parse(name, varargin{:});
   kind = 'toolbox';
   if parser.Results.asproject
      kind = 'project';
   end
   if strcmp(char(name), 'all') && ~parser.Results.asproject
      directory = readtbdirectory(gettbdirectorypath());
      for k = 1:height(directory)
         deactivate(directory.name{k});
      end
      return
   end
   released = depledger('release', ['direct:' kind ':' lower(char(name))]);
   if ~released
      disp(['unchanged: no direct activation for ' char(name)]);
   end
end
