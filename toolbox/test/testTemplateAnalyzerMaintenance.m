classdef testTemplateAnalyzerMaintenance < matlab.unittest.TestCase
   %TESTTEMPLATEANALYZERMAINTENANCE Preserve helper behavior during maintenance.

   properties
      % Every test writes only inside its registered temporary fixture.
      Scratch
      Template
   end

   methods (TestClassSetup)
      function addTemplatePath(testCase)
         % The package path lets the suite run directly from the repo root.
         import matlab.unittest.fixtures.PathFixture
         testCase.Template = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture( ...
            fullfile(testCase.Template, 'toolbox')));
      end
   end

   methods (TestMethodSetup)
      function ownFixture(testCase)
         % Register cleanup before creating any input or metadata files.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         folder = testCase.applyFixture(TemporaryFolderFixture);
         testCase.Scratch = folder.Folder;
      end
   end

   methods (Test)
      function findSubdirKeepsDefaultScope(testCase)
         % Only lowercase .m files in the requested folder belong by default.
         testCase.seedDirectory();
         expected = {fullfile(testCase.Scratch, 'alpha.m')};
         returned = tbx.internal.findSubdir(testCase.Scratch);
         testCase.verifyEqual(returned, expected);
      end

      function findSubdirIncludesNestedFiles(testCase)
         % Directory recursion adds nested files without admitting other types.
         testCase.seedDirectory();
         expected = sort({fullfile(testCase.Scratch, 'alpha.m'); ...
            fullfile(testCase.Scratch, 'nested', 'beta.m')});
         returned = tbx.internal.findSubdir(testCase.Scratch, 'Recurse', true);
         testCase.verifySize(returned, [2, 1]);
         testCase.verifyEqual(sort(returned), expected);
      end

      function findSubdirKeepsEmptyOutput(testCase)
         % An empty directory preserves the released empty cell shape.
         expected = cell(0, 0);
         returned = tbx.internal.findSubdir(testCase.Scratch);
         testCase.verifyEqual(returned, expected);
      end

      function findSubdirRejectsInvalidRecurse(testCase)
         % The existing parser accepts logical scalars, not numeric flags.
         testCase.verifyError(@() tbx.internal.findSubdir( ...
            testCase.Scratch, 'Recurse', 1), ...
            'MATLAB:InputParser:ArgumentFailedValidation');
      end

      function bibliographyKeepsFirstReleaseAndDefaultName(testCase)
         % The first product supplies the release, even when it is not MATLAB.
         import matlab.unittest.fixtures.CurrentFolderFixture
         writeBibliography = testCase.bibliographyFixture('(R1986a)');
         testCase.applyFixture(CurrentFolderFixture(testCase.Scratch));
         writeBibliography();
         expected = sprintf([ ...
            '@manual{MATLAB:R1986a_u7,\n' ...
            '  address = {Natick, Massachusetts},\n' ...
            '  organization = {The Mathworks, Inc.},\n' ...
            '  title = {{MATLAB version 9.9.9 (fixture) Update 7}},\n' ...
            '  year = {1986},\n}\n']);
         returned = fileread(fullfile(testCase.Scratch, ...
            'matlab_cite_key_R1986a_u7.bib'));
         testCase.verifyEqual(returned, expected);
      end

      function bibliographyFallbackUsesMatlabDate(testCase)
         % A nonstandard first release must use MATLAB's distinct date year.
         writeBibliography = testCase.bibliographyFixture('(development)');
         filename = fullfile(testCase.Scratch, 'requested.bib');
         testCase.writeText(filename, 'old content');
         writeBibliography(filename);
         expected = sprintf([ ...
            '@manual{MATLAB:development_u7,\n' ...
            '  address = {Natick, Massachusetts},\n' ...
            '  organization = {The Mathworks, Inc.},\n' ...
            '  title = {{MATLAB version 9.9.9 (fixture) Update 7}},\n' ...
            '  year = {2004},\n}\n']);
         returned = fileread(filename);
         testCase.verifyEqual(returned, expected);
      end
   end

   methods (Access = private)
      function seedDirectory(testCase)
         % Fixed names distinguish filtering from directory recursion.
         mkdir(fullfile(testCase.Scratch, 'nested'));
         names = {'alpha.m', 'ignore.txt', 'UPPER.M', ...
            fullfile('nested', 'beta.m')};
         for index = 1:numel(names)
            testCase.writeText(fullfile(testCase.Scratch, names{index}), '');
         end
      end

      function callback = bibliographyFixture(testCase, firstRelease)
         % Execute an unchanged helper copy with private metadata providers.
         import matlab.unittest.fixtures.PathFixture
         [~, token] = fileparts(testCase.Scratch);
         namespace = matlab.lang.makeValidName(['bib_' token]);
         root = fullfile(testCase.Scratch, 'metadata');
         internal = fullfile(root, ['+' namespace], '+internal');
         privateFolder = fullfile(internal, 'private');
         mkdir(privateFolder);
         source = fullfile(testCase.Template, 'toolbox', '+tbx', ...
            '+internal', 'writematlabbib.m');
         target = fullfile(internal, 'writematlabbib.m');
         copyfile(source, target);
         expected = fileread(source);
         returned = fileread(target);
         testCase.assertEqual(returned, expected);

         % Different release/date rows expose accidental first-row substitution.
         products = struct('Name', {'Other Product', 'MATLAB'}, ...
            'Version', {'1.0', '2.0'}, ...
            'Release', {firstRelease, '(R2004b)'}, ...
            'Date', {'01-Feb-1986', '03-Mar-2004'});
         save(fullfile(privateFolder, 'metadata.mat'), 'products');
         testCase.writeText(fullfile(privateFolder, 'ver.m'), sprintf([ ...
            'function info = ver(varargin)\n' ...
            '%%VER Supply private product metadata to the copied helper.\n' ...
            'data = load(fullfile(fileparts(mfilename(''fullpath'')), ' ...
            '''metadata.mat''), ''products'');\n' ...
            'info = data.products;\n' ...
            'if nargin == 1\n' ...
            '   assert(strcmpi(varargin{1}, ''MATLAB''));\n' ...
            '   info = info(strcmp({info.Name}, ''MATLAB''));\n' ...
            'end\nend\n']));
         testCase.writeText(fullfile(privateFolder, 'version.m'), sprintf([ ...
            'function text = version\n' ...
            '%%VERSION Supply a fixed update suffix for the fixture.\n' ...
            'text = ''9.9.9 (fixture) Update 7'';\nend\n']));
         testCase.applyFixture(PathFixture(root));
         callback = str2func([namespace '.internal.writematlabbib']);
      end

      function writeText(~, filename, text)
         % Preserve literal LF bytes and close the fixture file on failure.
         fid = fopen(filename, 'wb');
         assert(fid >= 0);
         closeFile = onCleanup(@() fclose(fid));
         fwrite(fid, uint8(text), 'uint8');
      end
   end
end
