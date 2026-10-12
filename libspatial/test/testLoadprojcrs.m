classdef testLoadprojcrs < matlab.unittest.TestCase
   %TESTLOADPROJCRS Resolve named projections and the polygon consumer.

   properties (TestParameter)
      % CRS authority identifiers define the named projection expectations.
      projection = struct( ...
         'easeNorth', {{'ease-north', 6931, 'EPSG'}}, ...
         'easeSouth', {{'ease-south', 6932, 'EPSG'}}, ...
         'easeGlobal', {{'ease-global', 6933, 'EPSG'}}, ...
         'sipsn', {{'sipsn', 3413, 'EPSG'}}, ...
         'spsn', {{'spsn', 3413, 'EPSG'}}, ...
         'psn', {{'psn', 102018, 'ESRI'}}, ...
         'utm22n', {{'utm22n', 32622, 'EPSG'}}, ...
         'aka', {{'aka', 3338, 'EPSG'}})
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve the public helpers from this test's repository.
         import matlab.unittest.fixtures.PathFixture
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(root, IncludingSubfolders=true));
      end
   end

   methods (Test)
      function namedProjection(testCase, projection)
         % The native CRS constructor defines the expected projection.
         [name, code, authority] = projection{:};
         expected = projcrs(code, 'Authority', authority);
         returned = loadprojcrs(name);
         testCase.verifyEqual(returned, expected)
      end

      function polygonConsumer(testCase)
         % The selected CRS must reach the polygon's geographic conversion.
         poly = polyshape([-40, -39, -39, -40], [70, 70, 71, 71]);
         [expectedX, expectedY] = projfwd(projcrs(3413), ...
            poly.Vertices(:, 2), poly.Vertices(:, 1));
         returned = polyshape2geostruct(poly, 'sipsn');
         testCase.verifyEqual(returned.X, expectedX, 'AbsTol', 1e-8)
         testCase.verifyEqual(returned.Y, expectedY, 'AbsTol', 1e-8)
      end

      function rejectsUnknownProjection(testCase)
         % Invalid identifiers must fail at the native argument validator.
         testCase.verifyError(@() loadprojcrs('not-a-projection'), ...
            'MATLAB:validators:mustBeMember')
      end
   end
end
