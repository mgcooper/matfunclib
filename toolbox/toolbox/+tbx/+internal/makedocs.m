function makedocs(varargin)
   %MAKEDOCS Publish toolbox documentation as html files.
   %
   %  tbx.internal.makedocs()
   %  tbx.internal.makedocs('docpages', 'functions')
   %  tbx.internal.makedocs(Parts=["docpages", "functions"])
   %  tbx.internal.makedocs(M2htmlPath=FOLDER, Template=NAME)
   %
   % Parts selects docpages, demos, functions or docsearch; the default builds
   % all four. Docpages publishes every M-file in toolbox/docs. Demos exports
   % the live scripts and converts them to Octave-compatible M-files.
   % Functions uses m2html, and docsearch indexes the resulting help pages.
   %
   % M2htmlPath names the folder holding m2html.m. An empty value uses
   % M2HTML_PATH, then m2html on the MATLAB path. Template defaults to the
   % generic blue template shipped with m2html. A project template under
   % toolbox/docs/templates/m2html/NAME is copied into m2html's templates
   % folder before use. That copy writes outside the project.
   %
   % Note: if the repo publishes from docs/, the default action publishes
   % index.html using Jekyll. Use a .nojekyll file for custom builds.
   % GettingStarted.html is also copied to the project's docs/index.html.
   % Each published page keeps the first of pixel-equal PNGs, including an
   % intentional identical repeat. Distinct colors and transparency remain.
   %
   % See also: publish, export, builddocsearchdb, convertlivescripts

   %% Parse inputs

   % Use inputParser once and keep positional part selectors.
   validparts = {'docpages', 'demos', 'functions', 'docsearch'};
   ispart = cellfun(@(arg) (ischar(arg) || ...
      (isstring(arg) && isscalar(arg))) && ...
      any(strcmp(arg, validparts)), varargin);
   firstoption = find(~ispart, 1);
   if isempty(firstoption)
      firstoption = numel(varargin) + 1;
   end
   parts = validparts;
   if firstoption > 1
      parts = varargin(1:firstoption-1);
   end
   textscalar = @(arg) (ischar(arg) && (isrow(arg) || isempty(arg))) || ...
      (isstring(arg) && isscalar(arg));
   parser = inputParser;
   parser.FunctionName = mfilename;
   parser.PartialMatching = false;
   addParameter(parser, 'Parts', parts);
   addParameter(parser, 'M2htmlPath', '', textscalar);
   addParameter(parser, 'Template', 'blue', textscalar);
   parse(parser, varargin{firstoption:end});
   opts = parser.Results;
   parts = string(opts.Parts);
   parts = parts(:);
   mustBeMember(parts, string(validparts))
   mustBeNonzeroLengthText(opts.Template)

   %% Set paths

   % The package helpers locate the stamped toolbox without a fixed namespace.
   [~, pkgfolder] = mpackagename();
   tbxpath = toolboxpath();
   demopath = fullfile(tbxpath, 'demos');
   docspath = fullfile(tbxpath, 'docs');
   htmlpath = fullfile(docspath, 'html');
   indexpath = fullfile(projectpath(), 'docs');
   m2htmlpath = fullfile(htmlpath, 'm2html');
   if any(parts == "docpages")
      assert(isfolder(docspath), 'makedocs:docsNotFound', ...
         'The docs folder is missing: %s', docspath)
   end
   if ~isfolder(htmlpath)
      mkdir(htmlpath)
   end

   % publish reads sources from the path; restore it on success or failure.
   oldpath = path;
   restorepath = onCleanup(@() path(oldpath));
   if isfolder(docspath)
      addpath(docspath)
   end
   mpubopts = struct('format', 'html', 'outputDir', htmlpath, ...
      'useNewFigure', false);

   %% Publish live scripts as demo HTML files and Octave-compatible M-files

   if any(parts == "demos")
      % Preserve live-script export and the existing conversion/backup behavior.
      assert(isfolder(demopath), 'makedocs:demosNotFound', ...
         'The demos folder is missing: %s', demopath)
      filelist = dir(fullfile(demopath, '*.mlx'));
      for n = 1:numel(filelist)
         demofile = fullfile(filelist(n).folder, filelist(n).name);
         [~, filename] = fileparts(demofile);
         export(demofile, fullfile(htmlpath, [filename '.html']));
      end
      convertlivescripts();
   end

   %% Publish the example documentation using publish

   if any(parts == "docpages")
      % Discover shared documentation sources without a project-specific roster.
      sources = dir(fullfile(docspath, '*.m'));
      for n = 1:numel(sources)
         htmlfile = publish(fullfile(sources(n).folder, sources(n).name), mpubopts);
         droprepeatedimages(htmlfile)
      end

      % GitHub builds read the landing page from the project's top-level docs/.
      landing = fullfile(htmlpath, 'GettingStarted.html');
      if isfile(landing)
         if ~isfolder(indexpath)
            mkdir(indexpath)
         end
         copyfile(landing, fullfile(indexpath, 'index.html'));
      end
   end

   %% Publish the function documentation using m2html

   if any(parts == "functions")
      % Resolve m2html before entering the toolbox folder.
      folder = char(opts.M2htmlPath);
      if isempty(folder)
         folder = getenv('M2HTML_PATH');
      end
      if isempty(folder)
         folder = fileparts(which('m2html'));
      end
      if isempty(folder) || ~isfile(fullfile(folder, 'm2html.m'))
         error('makedocs:m2htmlNotFound', ...
            ['m2html.m was not found. Pass M2htmlPath, set M2HTML_PATH, ' ...
            'or add m2html to the MATLAB path.'])
      end
      [~, attributes] = fileattrib(folder);
      folder = attributes.Name;
      addpath(folder)

      % m2html reads template names from its own templates folder.
      name = char(opts.Template);
      if contains(name, {'/', '\'}) || any(strcmp(name, {'.', '..'}))
         error('makedocs:invalidTemplate', 'Template must name one folder.')
      end
      shipped = fullfile(docspath, 'templates', 'm2html', name);
      target = fullfile(folder, 'templates', name);
      if isfolder(shipped)
         copyfile(shipped, target, 'f');
      end
      if ~isfolder(target)
         error('makedocs:templateNotFound', ...
            'No project or m2html template folder named %s.', name)
      end

      % Relative namespace paths let m2html mirror only public source files.
      if ~isfolder(m2htmlpath)
         mkdir(m2htmlpath)
      end
      job = withcd(tbxpath);
      m2html( ...
         'mfiles', pkgfolder, ...             % public namespace source folder
         'htmldir', m2htmlpath, ...           % separate generated function pages
         'recursive', 'off', ...             % exclude private and nested packages
         'source', 'on', ...                 % include function source code
         'download', 'off', ...              % omit links to source downloads
         'syntaxHighlighting', 'on', ...     % show MATLAB syntax in source pages
         'globalHypertextLinks', 'off', ...  % avoid links outside this namespace
         'graph', 'on', ...                  % preserve the Graphviz dependency graph
         'indexFile', 'function_index', ...  % function index basename
         'template', name, ...               % selected m2html template
         'verbose', 'on');
      delete(job)
   end

   %% Build a doc search database

   % Search must index the pages generated by every selected part above.
   if any(parts == "docsearch")
      builddocsearchdb(htmlpath)
   end
   delete(restorepath)
end
