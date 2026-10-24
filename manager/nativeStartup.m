%NATIVESTARTUP Keep manager command paths independent of native Project close.
% The generator gives Manager no native-owned path entries. This path-only
% startup leaves commands callable after referenced Projects close, without
% selecting a working project, running config, or changing user preferences.
addpath(genpath(fileparts(mfilename('fullpath'))));
