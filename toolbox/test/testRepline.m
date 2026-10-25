classdef testRepline < matlab.unittest.TestCase
   %TESTREPLINE Protect replacement bytes and the ownership of open files.

   properties
      Folder
   end

   properties (TestParameter)
      AppendBlanks = {false, true}
      Replacement = struct( ...
         'charRow', {{'alpha', sprintf('start\nMATCH\nalpha\nend\n'), ...
            sprintf('start\nMATCH\n\nalpha\n\nend\n')}}, ...
         'charMatrix', {{['ab'; 'cd'], sprintf('start\nMATCH\nacbd\nend\n'), ...
            sprintf('start\nMATCH\n\nacbd\n\nend\n')}}, ...
         'cellMatrix', {{{'a', 'b'; 'c', 'd'}, sprintf('start\nMATCH\na\nc\nb\nd\nend\n'), ...
            sprintf('start\nMATCH\n\na\nc\nb\nd\n\nend\n')}}, ...
         'stringMatrix', {{["a", "b"; "c", "d"], sprintf('start\nMATCH\na\nc\nb\nd\nend\n'), ...
            sprintf('start\nMATCH\n\na\nc\nb\nd\n\nend\n')}}, ...
         'emptyCell', {{cell(0, 0), sprintf('start\nMATCH\nend\n'), ...
            sprintf('start\nMATCH\n\n\nend\n')}}, ...
         'emptyString', {{strings(0, 0), sprintf('start\nMATCH\n\nend\n'), ...
            sprintf('start\nMATCH\n\n\n\nend\n')}})
      InvalidReplacement = struct( ...
         'missingScalar', {{string(missing), 'MATLAB:string:MissingNotSupported'}}, ...
         'missingMatrix', {{["a", string(missing); "c", "d"], 'MATLAB:string:MissingNotSupported'}}, ...
         'mixedCell', {{{'a', 7}, 'MATLAB:printf:invalidInputType'}})
   end

   methods (TestClassSetup)
      function useTrackedProviders(testCase)
         %USETRACKEDPROVIDERS Exercise the template entry point and its real
         % dependency.
         templateRoot = fileparts(fileparts(mfilename('fullpath')));
         repository = fileparts(templateRoot);
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            fullfile(templateRoot, 'toolbox')));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            fullfile(repository, 'functools')));
      end
   end

   methods (TestMethodSetup)
      function createOwnedFiles(testCase)
         %CREATEOWNEDFILES Keep test data and emergency leak cleanup outside
         % the source.
         fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
         testCase.Folder = fixture.Folder;
         before = openedFiles();
         testCase.addTeardown(@() closeOwnedLeaks(fixture.Folder, before));
      end
   end

   methods (Test)
      function preservesLiteralBytes(testCase, Replacement, AppendBlanks)
         %PRESERVESLITERALBYTES Distinguish array order from the two
         % empty-array cases.
         target = fullfile(testCase.Folder, 'input.txt');
         writeBytes(target, sprintf('start\nMATCH\nend\n'));
         expected = Replacement{2 + double(AppendBlanks)};
         replace(target, Replacement{1}, AppendBlanks);
         returned = fileread(target);
         testCase.verifyEqual(returned, expected);
      end

      function preservesDestinationOnFormattingError(testCase, InvalidReplacement, AppendBlanks)
         %PRESERVESDESTINATIONONFORMATTINGERROR Fail before truncation or
         % owned-handle leakage.
         target = fullfile(testCase.Folder, 'input.txt');
         expected = sprintf('start\nMATCH\nend\n');
         writeBytes(target, expected);
         unrelatedPath = fullfile(testCase.Folder, 'unrelated.txt');
         unrelated = fopen(unrelatedPath, 'w');
         testCase.assertGreaterThanOrEqual(unrelated, 3);
         testCase.addTeardown(@() fclose(unrelated));
         expectedHandles = openedFiles();
         expectedIdentifier = InvalidReplacement{2};
         testCase.verifyError(@() replace(target, InvalidReplacement{1}, AppendBlanks), ...
            expectedIdentifier);
         returned = fileread(target);
         returnedHandles = openedFiles();
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(returnedHandles, expectedHandles);
         testCase.verifyEqual(fopen(unrelated), unrelatedPath);
         testCase.verifyGreaterThan(fprintf(unrelated, 'still open\n'), 0);
      end

      function preservesReadOnlyDestination(testCase)
         %PRESERVESREADONLYDESTINATION Keep bytes and handles intact when
         % output cannot open.
         target = fullfile(testCase.Folder, 'readonly.txt');
         expected = sprintf('start\nMATCH\nend\n');
         writeBytes(target, expected);
         testCase.addTeardown(@() fileattrib(target, '+w', 'u'));
         testCase.assertTrue(fileattrib(target, '-w', 'a'));
         expectedHandles = openedFiles();
         expectedIdentifier = 'MATLAB:FileIO:InvalidFid';
         testCase.verifyError(@() replace(target, 'alpha', false), expectedIdentifier);
         returned = fileread(target);
         returnedHandles = openedFiles();
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(returnedHandles, expectedHandles);
      end
   end
end

function replace(target, replacement, append)
%REPLACE Exercise the existing option form without adding another parser.
arguments
   target (1, :) char
   replacement
   append (1, 1) logical
end
if append
   tbx.internal.repline(target, {'MATCH'}, replacement, 'appendblanks');
else
   tbx.internal.repline(target, {'MATCH'}, replacement);
end
end

function writeBytes(target, bytes)
%WRITEBYTES Close each fixture writer before calling the real helper.
arguments
   target (1, :) char
   bytes (1, :) char
end
fid = fopen(target, 'wb');
assert(fid >= 3);
cleanup = onCleanup(@() fclose(fid));
assert(fwrite(fid, uint8(bytes), 'uint8') == numel(uint8(bytes)));
end

function closeOwnedLeaks(folder, before)
%CLOSEOWNEDLEAKS Keep a failed baseline test from leaking descriptors into
% other tests.
arguments
   folder (1, :) char
   before double
end
extra = setdiff(openedFiles(), before);
for n = 1:numel(extra)
   target = fopen(extra(n));
   if startsWith(string(target), string(folder) + filesep)
      fclose(extra(n));
   end
end
end
