classdef testGetCasesCleanup < matlab.unittest.TestCase
   %TESTGETCASESCLEANUP Preserve completion output and owned file cleanup.

   properties
      % Each fixture stays outside the template and its caller source.
      FixtureRoot
      Scratch
   end

   methods (TestClassSetup)
      function prepareTemplate(testCase)
         % Resolve the maintained template without requiring caller path setup.
         import matlab.unittest.fixtures.PathFixture
         import matlab.unittest.fixtures.TemporaryFolderFixture
         template = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture(fullfile(template, 'toolbox')));
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.FixtureRoot = fixture.Folder;
         mkdir(fullfile(fixture.Folder, 'private'));
         copyfile(fullfile(template, 'toolbox', '+tbx', '+internal', ...
            'private', 'getCases.m'), ...
            fullfile(fixture.Folder, 'private', 'getCases.m'));

         % These real caller files exercise parser and source-open failures.
         writelines(["function returned = cleanupOutsideSwitch()"; ...
            "   %CLEANUPOUTSIDESWITCH Read a caller without a switch."; ...
            "   returned = getCases();"; "end"], ...
            fullfile(fixture.Folder, 'cleanupOutsideSwitch.m'));
         writelines(["function returned = cleanupMissingSource()"; ...
            "   %CLEANUPMISSINGSOURCE Remove this disposable caller only."; ...
            "   delete([mfilename('fullpath') '.m']);"; ...
            "   switch 'inspect'"; "      case 'alpha'"; ...
            "         returned = 'first';"; "      otherwise"; ...
            "         returned = getCases();"; "   end"; "end"], ...
            fullfile(fixture.Folder, 'cleanupMissingSource.m'));
         testCase.applyFixture(PathFixture(fixture.Folder));
      end
   end

   methods (TestMethodSetup)
      function ownSentinel(testCase)
         % The open sentinel belongs to the test, not to the inspected helper.
         fixture = testCase.applyFixture( ...
            matlab.unittest.fixtures.TemporaryFolderFixture);
         testCase.Scratch = fixture.Folder;
      end
   end

   methods (Test)
      function publicCompletionsKeepLiteralOrder(testCase)
         % The public switch declares these six choices in this order.
         returned = testCase.observe( ...
            @() tbx.internal.completions('completions'));
         expected = {'completions'; 'open'; 'privatefunction'; ...
            'folders'; 'subfolders'; 'help'};
         testCase.verifyEqual(returned.value, expected);
         testCase.verifyEmpty(returned.errorId);
         testCase.verifyCleanup(returned);
      end

      function parserFailureKeepsHandles(testCase)
         % Reading succeeds before the real parser rejects this caller.
         returned = testCase.observe(@() cleanupOutsideSwitch());
         expected = 'getCases:not_in_switch';
         testCase.verifyEqual(returned.errorId, expected);
         testCase.verifyCleanup(returned);
      end

      function missingSourceKeepsHandles(testCase)
         % A caller whose source disappears must retain the source-open error.
         returned = testCase.observe(@() cleanupMissingSource());
         expected = 'getCases:io_error';
         testCase.verifyEqual(returned.errorId, expected);
         testCase.verifyCleanup(returned);
      end
   end

   methods (Access = private)
      function returned = observe(testCase, call)
         % Record one native call while an unrelated writable file stays open.
         marker = fullfile(testCase.Scratch, 'sentinel.txt');
         fid = fopen(marker, 'w+');
         testCase.assertGreaterThanOrEqual(fid, 0);
         cleanup = onCleanup(@() fclose(fid));
         fwrite(fid, sprintf('unrelated sentinel\n'), 'char');
         before = sort(openedFiles());
         beforePosition = ftell(fid);

         % Preserve the returned error while observing destructor warnings.
         value = [];
         errorId = '';
         lastwarn('');
         try
            value = call();
         catch err
            errorId = err.identifier;
         end
         [warningMessage, warningId] = lastwarn;
         after = sort(openedFiles());
         afterPosition = ftell(fid);
         markerName = fopen(fid);
         fseek(fid, 0, 'bof');
         markerBytes = fread(fid, Inf, '*uint8').';
         returned = struct('value', {value}, 'errorId', errorId, ...
            'warningId', warningId, 'warningMessage', warningMessage, ...
            'beforeHandles', before(:), ...
            'afterHandles', after(:), 'marker', marker, ...
            'markerName', markerName, 'beforePosition', beforePosition, ...
            'afterPosition', afterPosition, 'markerBytes', markerBytes);
         clear cleanup
      end

      function verifyCleanup(testCase, returned)
         % Cleanup must preserve unrelated handles, offsets and literal data.
         expected = returned.beforeHandles;
         testCase.verifyEqual(returned.afterHandles, expected);
         testCase.verifyEqual(returned.markerName, returned.marker);
         testCase.verifyEqual(returned.beforePosition, 19);
         testCase.verifyEqual(returned.afterPosition, 19);
         expected = uint8(sprintf('unrelated sentinel\n'));
         testCase.verifyEqual(returned.markerBytes, expected);
         testCase.verifyEmpty(returned.warningId, returned.warningMessage);
         testCase.verifyEmpty(returned.warningMessage);
      end
   end
end
