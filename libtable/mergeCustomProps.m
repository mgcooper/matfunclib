function mergedProps = mergeCustomProps(tbls, opts)
   %MERGECUSTOMPROPS Merge custom properties of tables.
   %
   %  mergedProps = mergeCustomProps(T1,T2, ..., TN)
   %
   % Example
   %
   % T1 = table;
   % T2 = table;
   % T1 = settableprops(T1,{'shared','unique1'},'table',{'sharedval1','1'})
   % T2 = settableprops(T2,{'shared','unique2','other3'},'table',{'sharedval2','2','3'})
   % mergedProps = mergeCustomProps(T1,T2,KeepUniqueProps=false)
   % only 'shared' and 'unique1' will be returned,
   %
   % KeepUniqueProps=true retains every input property name. False retains
   % the first input's names. Both modes preserve declared property scope.
   % Dimension=1 aligns variable properties by stable first-appearance names.
   % Dimension=2 appends them in input variable order. VariableNames can
   % specify a permutation of the complete output names.
   % Shared variables require equal defined metadata values. Absent values
   % require a standard missing value that preserves the metadata class.
   % Table properties concatenate in input order. If concatenation fails,
   % the legacy fallback replaces the later value with missing entries.
   % The fallback can discard information; unsupported fallbacks still fail.
   %
   % Notes:
   % https://www.mathworks.com/matlabcentral/answers/1742615-how-to-check-for-a-custom-property-in-a-table
   % https://www.mathworks.com/matlabcentral/answers/1469851-determining-whether-a-table-s-customproperties-are-table-or-variable
   %
   % Matt Cooper, 20-May-2023, https://github.com/mgcooper
   %
   % See also: stacktables

   arguments (Repeating)
      tbls tabular
   end

   arguments
      opts.KeepUniqueProps (1,1) logical = true
      opts.Dimension (1,1) double = 1
      opts.VariableNames (1,:) string
   end

   % Validate output names before constructing scoped metadata.
   assert(~isempty(tbls), 'mergeCustomProps:EmptyInput', ...
      'Provide at least one table or timetable.')
   assert(ismember(opts.Dimension, [1 2]), ...
      'mergeCustomProps:InvalidDimension', 'Dimension must be 1 or 2.')
   names = cellfun(@(tbl) string(tbl.Properties.VariableNames), tbls, ...
      'UniformOutput', false);
   expectedNames = [names{:}];
   if opts.Dimension == 1
      expectedNames = unique(expectedNames, 'stable');
   else
      assert(numel(unique(expectedNames)) == numel(expectedNames), ...
         'mergeCustomProps:DuplicateVariables', ...
         'Horizontal inputs must have unique combined variable names.')
   end
   if isfield(opts, 'VariableNames')
      outputNames = opts.VariableNames;
      assert(numel(outputNames) == numel(expectedNames) && ...
         numel(unique(outputNames)) == numel(outputNames) && ...
         all(ismember(expectedNames, outputNames)), ...
         'mergeCustomProps:InvalidVariableNames', ...
         'VariableNames must be a permutation of all output names.')
   else
      outputNames = expectedNames;
   end

   % A width-matched holder preserves variable declarations in the result.
   holder = array2table(zeros(0, numel(outputNames)), ...
      'VariableNames', cellstr(outputNames));
   customProps = cellfun(@(tbl) tbl.Properties.CustomProperties, tbls, 'un', 0);
   propNames = cellfun(@fieldnames, customProps, 'UniformOutput', false);
   selected = propNames{1};
   if opts.KeepUniqueProps
      selected = unique(vertcat(propNames{:}), 'stable');
   end

   % Property-name selection must not change scope or contributor order.
   for n = 1:numel(selected)
      name = selected{n};
      present = cellfun(@(list) ismember(name, list), propNames);
      contributors = tbls(present);
      values = cellfun(@(props) props.(name), customProps(present), ...
         'UniformOutput', false);
      scopes = strings(size(contributors));
      for k = 1:numel(contributors)
         scopes(k) = propertyScope(contributors{k}, name);
      end
      assert(all(scopes == scopes(1)), 'mergeCustomProps:ScopeConflict', ...
         'Property "%s" has different declared scopes.', name)
      if scopes(1) == "table"
         value = mergeTableValues(values);
      else
         value = mergeVariableValues(values, names(present), outputNames);
      end
      holder = addprop(holder, name, scopes(1));
      holder.Properties.CustomProperties.(name) = value;
   end
   mergedProps = holder.Properties.CustomProperties;
end

function scope = propertyScope(tbl, name)
   %PROPERTYSCOPE Observe declared scope without inspecting the user's value.
   probe = tbl([], :);
   if width(probe) == 0
      variable = matlab.lang.makeUniqueStrings('scopeProbe', ...
         probe.Properties.DimensionNames);
      probe.(variable) = zeros(0, 1);
   end
   probe.Properties.CustomProperties.(name) = 1:width(probe);
   probe = probe(:, []);
   if isempty(probe.Properties.CustomProperties.(name))
      scope = "variable";
   else
      scope = "table";
   end
end

function merged = mergeTableValues(values)
   %MERGETABLEVALUES Retain the existing table-property conversion and fallback.
   merged = values{1};
   for n = 2:numel(values)
      prop1 = merged;
      prop2 = values{n};

      % For now, the try should catch these type errors, but to use this, it
      % has to go after the char to string conversion
      % Check if property types match
      % if ~strcmp(class(prop1), class(prop2))
      %    error('Property "%s" has different types in different tables.', propName);
      % end

      % Nested tables retain the same vertical composition behavior.
      if istable(prop1) && istable(prop2)
         merged = stacktables(prop1, prop2);
      else
         % Convert char and cellstr to string arrays.
         [prop1, prop2] = convertCharsToStrings(prop1, prop2);
         try
            % Concatenation retains every compatible contributing value.
            merged = [prop1; prop2];
         catch
            % The legacy fallback replaces incompatible later values.
            missingVal = getMissingValue(class(prop1));
            merged = [prop1; repmat(missingVal, numel(prop2), 1)];
         end
      end
   end
end

function merged = mergeVariableValues(values, names, outputNames)
   %MERGEVARIABLEVALUES Keep each defined value attached to its variable name.
   initialized = ~cellfun(@isempty, values);
   if ~any(initialized)
      merged = values{1};
      return
   end
   values = values(initialized);
   names = names(initialized);
   classes = cellfun(@class, values, 'UniformOutput', false);
   assert(all(strcmp(classes, classes{1})), ...
      'mergeCustomProps:IncompatibleClasses', ...
      'Variable metadata contributors must have the same class.')

   % An assigned missing value may be replaced by a later defined value.
   elements = cell(1, numel(outputNames));
   assigned = false(size(elements));
   for n = 1:numel(values)
      [~, indices] = ismember(names{n}, outputNames);
      for k = 1:numel(indices)
         index = indices(k);
         value = values{n}(k);
         if ~assigned(index) || isMissing(elements{index})
            elements{index} = value;
            assigned(index) = true;
         elseif ~isMissing(value) && ~isequaln(elements{index}, value)
            error('mergeCustomProps:ValueConflict', ...
               'Variable "%s" has conflicting metadata values.', ...
               outputNames(index))
         end
      end
   end

   % Fill only absent variables, using a lossless class-specific missing value.
   if any(~assigned)
      value = missingValue(values);
      elements(~assigned) = {value};
   end
   try
      merged = [elements{:}];
   catch failure
      error('mergeCustomProps:IncompatibleValues', ...
         'Variable metadata cannot be combined: %s', failure.message)
   end
end

function tf = isMissing(value)
   %ISMISSING Treat unsupported value classes as defined metadata.
   try
      tf = all(ismissing(value), 'all');
   catch
      tf = false;
   end
end

function value = missingValue(values)
   %MISSINGVALUE Preserve class metadata without inventing zeros or objects.
   prototype = values{1};
   value = prototype(1);
   switch class(prototype)
      case {'double', 'single', 'string', 'datetime', 'duration', ...
            'calendarDuration', 'categorical'}
         value(:) = missing;
      case 'cell'
         assert(all(cellfun(@iscellstr, values)), ...
            'mergeCustomProps:MissingValueUnsupported', ...
            ['Only cell arrays of character vectors have a standard ' ...
            'missing value.'])
         value = {''};
      otherwise
         error('mergeCustomProps:MissingValueUnsupported', ...
            'Class "%s" has no lossless missing metadata value.', ...
            class(prototype))
   end
end

% These retained alternatives document the earlier name-selection approach.
% Find shared and unique property names
%sharedProps = intersect(fieldnames(mergedProps), fieldnames(props));
%uniqueProps = setdiff(fieldnames(props), fieldnames(mergedProps));
% Unique properties are selected before merging contributor values.
% The alternative below would add them during shared-property merging.
% % If property does not exist in merged properties, add it
% T = addprop(T, propName, "table");
% T.Properties.CustomProperties.(propname) = prop2;
% mergedProps.(propName) = T.Properties.CustomProperties.(propname);

% BSD 3-Clause License
%
% Copyright (c) 2023, Matt Cooper (mgcooper)
% All rights reserved.
%
% Redistribution and use in source and binary forms, with or without
% modification, are permitted provided that the following conditions are met:
%
% 1. Redistributions of source code must retain the above copyright notice, this
%    list of conditions and the following disclaimer.
%
% 2. Redistributions in binary form must reproduce the above copyright notice,
%    this list of conditions and the following disclaimer in the documentation
%    and/or other materials provided with the distribution.
%
% 3. Neither the name of the copyright holder nor the names of its
%    contributors may be used to endorse or promote products derived from
%    this software without specific prior written permission.
%
% THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
% AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
% IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
% DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
% FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
% DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
% SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
% CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
% OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
% OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
