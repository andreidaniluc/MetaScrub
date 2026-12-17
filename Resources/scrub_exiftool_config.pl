# ExifTool config bundled with MetaScrub.
# Defines PNG text keywords that AI image generators write, so they can be
# removed (or kept) individually. ExifTool already knows "parameters".
%Image::ExifTool::UserDefined = (
    'Image::ExifTool::PNG::TextualData' => {
        prompt            => { Name => 'Prompt' },            # ComfyUI
        workflow          => { Name => 'Workflow' },          # ComfyUI
        negative_prompt   => { Name => 'NegativePrompt' },
        generation_data   => { Name => 'GenerationData' },    # Civitai / various
        'sd-metadata'     => { Name => 'SDMetadata' },        # InvokeAI (old)
        invokeai_metadata => { Name => 'InvokeAIMetadata' },  # InvokeAI
        invokeai_graph    => { Name => 'InvokeAIGraph' },     # InvokeAI
        Dream             => { Name => 'Dream' },             # InvokeAI (old)
        Source            => { Name => 'PNGSource' },         # NovelAI
        'Generation time' => { Name => 'GenerationTime' },    # NovelAI
        fooocus_scheme    => { Name => 'FooocusScheme' },     # Fooocus
        'ai_metadata'     => { Name => 'AIMetadata' },
    },
);
1;
