function varargout = activate(name, varargin)
   %ACTIVATE Make a registered toolbox or project available in this session.
   %
   % activate(NAME) selects the toolbox registry. Use 'asproject', true for
   % project names. Activation owns availability, never working selection,
   % native Projects, editor files, Config, or userhooks. Repeated requests
   % repair missing paths without rerunning safe Setup/setup selection.
   % 'goto' may precede or follow options; 'goto', false suppresses navigation.
   % Explicit 'pathloc' and 'except' replace that direct owner's path request.
   % See also: deactivate, workon, workoff, readmanifest

   % Validate the request and graph before acquiring paths or environment values.
   nargoutchk(0, 1)
   options = activationoptions(name, varargin{:});
   repaired = bootstrapfunctionpath();
   if options.asproject
      getprojectfolder(name);
   end
   nodes = activationgraph(char(name), options);
   kind = nodes(end).kind;
   owner = ['direct:' kind ':' lower(char(name))];
   depledger('acquire', owner, nodes, repaired);

   % Navigation is explicit and records only successful folder changes.
   if options.goto
      previous = pwd;
      cd(nodes(end).root);
      setenv('OLD_CWD', previous);
   end
   if ~options.silent
      disp(['activating ' char(name)]);
   end
   if nargout
      varargout{1} = true;
   end
end
