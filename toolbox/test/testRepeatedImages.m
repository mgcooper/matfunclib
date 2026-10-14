classdef testRepeatedImages < matlab.unittest.TestCase
   %TESTREPEATEDIMAGES Keep distinct PNGs and valid references during deduplication.

   properties
      % Every page, image and private-helper probe belongs to this fixture.
      Scratch
      HtmlFile
   end

   properties (TestParameter)
      % Published HTML may use either quote form, case or equals-sign spacing.
      Attribute = {'src="second.png"', 'src=''second.png''', ...
         'SRC = "second.png"', 'SrC = ''second.png'''}
   end

   methods (TestMethodSetup)
      function createPage(testCase)
         % The probe exposes only the copied private helper inside owned files.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         import matlab.unittest.fixtures.PathFixture
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.Scratch = fixture.Folder;
         internal = fullfile(testCase.Scratch, 'toolbox', '+imgcheck', '+internal');
         mkdir(fullfile(internal, 'private'))
         template = fileparts(fileparts(mfilename('fullpath')));
         copyfile(fullfile(template, 'toolbox', '+tbx', '+internal', ...
            'private', 'droprepeatedimages.m'), fullfile(internal, 'private'));
         writelines(["function clean(file)"; ...
            "   %CLEAN Exercise the real copied private helper."; ...
            "   % Keep this test probe out of the shipped package."; ...
            "   droprepeatedimages(file);"; "end"], fullfile(internal, 'clean.m'));
         testCase.applyFixture(PathFixture(fullfile(testCase.Scratch, 'toolbox')));
         testCase.HtmlFile = fullfile(testCase.Scratch, 'page.html');
         rehash;
      end
   end

   methods (Test)
      function dropsLaterEqualImagesAndKeepsDistinct(testCase, Attribute)
         % Equal pixels after a different figure still repeat the first image.
         first = uint8(cat(3, [0 10; 20 30], zeros(2), zeros(2)));
         distinct = uint8(cat(3, zeros(2), [40 50; 60 70], zeros(2)));
         imwrite(first, fullfile(testCase.Scratch, 'first.png'));
         imwrite(first, fullfile(testCase.Scratch, 'second.png'));
         imwrite(distinct, fullfile(testCase.Scratch, 'distinct.png'));
         page = ['<p>× café…</p><img src="first.png">' ...
            '<img src="distinct.png"><IMG ' Attribute '>'];
         testCase.writePage(page);
         imgcheck.internal.clean(testCase.HtmlFile);
         returned = fileread(testCase.HtmlFile, 'Encoding', 'UTF-8');
         expected = '<p>× café…</p><img src="first.png"><img src="distinct.png">';
         testCase.verifyEqual(returned, expected)
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'first.png')))
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'distinct.png')))
         testCase.verifyFalse(isfile(fullfile(testCase.Scratch, 'second.png')))
         testCase.verifyEqual(imread(fullfile(testCase.Scratch, 'distinct.png')), distinct)
      end

      function repeatedReferenceKeepsItsFileAndFirstTag(testCase)
         % Removing a later tag must not delete a file the first tag still uses.
         imwrite(uint8(ones(2)), fullfile(testCase.Scratch, 'same.png'));
         testCase.writePage('<img src="same.png"><img src="same.png">');
         imgcheck.internal.clean(testCase.HtmlFile);
         returned = fileread(testCase.HtmlFile, 'Encoding', 'UTF-8');
         expected = '<img src="same.png">';
         testCase.verifyEqual(returned, expected)
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'same.png')))
      end

      function indexedColorsRemainDistinct(testCase)
         % Equal indices can represent different visible colors in two PNGs.
         pixels = uint8([0 1; 1 0]);
         first = [1 0 0; 0 1 0];
         second = [0 0 1; 0 1 0];
         imwrite(pixels, first, fullfile(testCase.Scratch, 'red.png'));
         imwrite(pixels, second, fullfile(testCase.Scratch, 'blue.png'));
         expected = '<img src="red.png"><img src="blue.png">';
         testCase.writePage(expected);
         imgcheck.internal.clean(testCase.HtmlFile);
         returned = fileread(testCase.HtmlFile, 'Encoding', 'UTF-8');
         testCase.verifyEqual(returned, expected)
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'blue.png')))
      end

      function transparencyRemainsDistinct(testCase)
         % Equal RGB values with different alpha do not show the same figure.
         pixels = uint8(ones(2, 2, 3) * 100);
         imwrite(pixels, fullfile(testCase.Scratch, 'opaque.png'), ...
            'Alpha', uint8(ones(2) * 255));
         imwrite(pixels, fullfile(testCase.Scratch, 'transparent.png'), ...
            'Alpha', uint8(zeros(2)));
         expected = '<img src="opaque.png"><img src="transparent.png">';
         testCase.writePage(expected);
         imgcheck.internal.clean(testCase.HtmlFile);
         returned = fileread(testCase.HtmlFile, 'Encoding', 'UTF-8');
         testCase.verifyEqual(returned, expected)
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'transparent.png')))
      end

      function unreadableImageLeavesPageAndFilesIntact(testCase)
         % A later read failure must not leave the original page with lost files.
         imwrite(uint8(ones(2)), fullfile(testCase.Scratch, 'first.png'));
         imwrite(uint8(ones(2)), fullfile(testCase.Scratch, 'second.png'));
         expected = ['<img src="first.png"><img src="second.png">' ...
            '<img src="missing.png">'];
         testCase.writePage(expected);
         returned = false;
         try
            imgcheck.internal.clean(testCase.HtmlFile);
         catch
            returned = true;
         end
         testCase.verifyTrue(returned)
         testCase.verifyEqual(fileread(testCase.HtmlFile, 'Encoding', 'UTF-8'), expected)
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'second.png')))
      end

      function nonlocalImagesAreNotRemoved(testCase)
         % Published-page cleanup must not delete an input outside its folder.
         htmlfolder = fullfile(testCase.Scratch, 'html');
         mkdir(htmlfolder)
         testCase.HtmlFile = fullfile(htmlfolder, 'page.html');
         imwrite(uint8(ones(2)), fullfile(htmlfolder, 'local.png'));
         imwrite(uint8(ones(2)), fullfile(testCase.Scratch, 'input.png'));
         expected = '<img src="local.png"><img src="../input.png">';
         testCase.writePage(expected);
         imgcheck.internal.clean(testCase.HtmlFile);
         testCase.verifyEqual(fileread(testCase.HtmlFile, 'Encoding', 'UTF-8'), expected)
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'input.png')))
      end

      function readsSrcRatherThanDataSrc(testCase)
         % A distinct attribute must not replace the image's actual source.
         imwrite(uint8(ones(2)), fullfile(testCase.Scratch, 'first.png'));
         imwrite(uint8(ones(2)), fullfile(testCase.Scratch, 'second.png'));
         expected = '<img src="first.png" data-src="missing.png">';
         testCase.writePage([expected '<img src="second.png">']);
         imgcheck.internal.clean(testCase.HtmlFile);
         returned = fileread(testCase.HtmlFile, 'Encoding', 'UTF-8');
         testCase.verifyEqual(returned, expected)
         testCase.verifyTrue(isfile(fullfile(testCase.Scratch, 'first.png')))
      end
   end

   methods (Access = private)
      function writePage(testCase, text)
         % Explicit UTF-8 preserves scientific and non-English text around tags.
         fid = fopen(testCase.HtmlFile, 'w', 'n', 'UTF-8');
         guard = onCleanup(@() fclose(fid));
         fprintf(fid, '%s', text);
         delete(guard)
      end
   end
end
