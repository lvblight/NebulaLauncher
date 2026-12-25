$ErrorActionPreference = 'Stop'
$script:AppDataPath = Join-Path $env:LOCALAPPDATA 'NebulaLauncher'
$script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
try {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Add-Type -AssemblyName Microsoft.VisualBasic
} catch {
    $startupFailure = $_.ToString()
    try {
        New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
        [System.IO.File]::AppendAllText((Join-Path $script:AppDataPath 'startup-errors.log'), ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine + 'Échec du chargement des assemblies de démarrage :' + [Environment]::NewLine + $startupFailure + [Environment]::NewLine), $script:Utf8NoBom)
    } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        [void][System.Windows.Forms.MessageBox]::Show(('Nebula ne peut pas charger ses composants graphiques :' + [Environment]::NewLine + $startupFailure + [Environment]::NewLine + 'Journal : ' + (Join-Path $script:AppDataPath 'startup-errors.log')), 'Nebula Launcher', 'OK', 'Error')
    } catch { }
    exit 1
}

$script:AppDataPath = Join-Path $env:LOCALAPPDATA 'NebulaLauncher'
$script:ConfigPath = Join-Path $script:AppDataPath 'runtime-config.json'
$script:LegacyConfigPath = Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json'
$script:RuntimeRoot = Join-Path $script:AppDataPath 'engine'
$script:ProfilePath = Join-Path $script:AppDataPath 'profiles.json'
$script:LocalConfigPath = Join-Path $script:AppDataPath 'nebula-local.json'
$script:ConfigBackupPath = Join-Path $script:AppDataPath 'config-backups'
$script:SaveBackupPath = Join-Path $script:AppDataPath 'save-backups'
$script:LogPath = Join-Path $script:AppDataPath 'logs'
$script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$script:Controls = @{}
$script:ZenixPackageSha256 = '__ZENIX_PACKAGE_SHA256__'
$script:ZenixAsiSha256 = '__ZENIX_ASI_SHA256__'
$script:ViceHookSha256 = '__VICEHOOK_SHA256__'
$script:ZenixVersion = '__ZENIX_VERSION__'
$script:NavButtons = @{}

# Options accepted by the the engine 0.7.6 settings file, read from its source
# (crates/larp-game/src/settings.rs, tag v0.7.6). `default` is always accepted, and the engine also takes
# the number of a choice (0.65 for 65 %, crates/larp-hle/src/settings.rs parse). Other values are ignored.
$script:VodkaSwitch = @('off','on')
$script:VodkaQuality = @('low','medium','high','ultra')
$script:VodkaDrawScale = @('20%','30%','40%','50%','60%','70%','80%','90%','100%','125%','150%')
$script:VodkaDensityScale = @('0%','10%','25%','40%','50%','65%','75%','85%','100%','125%','150%')
$script:VodkaPictureKeys = [ordered]@{
    hdr=$script:VodkaSwitch; frame_rate=@('20','30','40','60','120'); upscaler=@('off','dlss','fsr','xess')
    hdr_peak_brightness=@((@(4..20 | ForEach-Object { [string]($_ * 100) }) + @('2500','3000','4000'))); hdr_black_level=@(0..20 | ForEach-Object { [string]($_ * 5) }); hdr_brightness=@(0..20 | ForEach-Object { [string]($_ * 5) })
    hdr_paper_white=@('80','100','120','150','180','203','250','300','400','500'); perf_alerts=@('auto','always','off')
    upscaler_mode=@('native','ultra quality','quality','balanced','performance','ultra performance')
    upscaler_sharpening=@('off','0.1','0.2','0.3','0.4','0.5','0.6','0.7','0.8','0.9','1'); upscaler_sharpener=@('rcas','cas','nis')
    ray_reconstruction=$script:VodkaSwitch; frame_generation=@('off','2x','3x','4x'); frame_generator=@('dlss','fsr','xess')
    reflex=@('off','on','boost'); texture_detail=@('full','1 level down','2 levels down')
    depth_of_field=$script:VodkaSwitch; first_person=$script:VodkaSwitch; vignette=$script:VodkaSwitch; aim_vignette=$script:VodkaSwitch
    dark_edges=$script:VodkaSwitch; heat_haze=$script:VodkaSwitch; draw_scale=$script:VodkaDrawScale; crowd_density=$script:VodkaDensityScale; traffic_density=$script:VodkaDensityScale
    motion_blur=$script:VodkaSwitch; display_mode=@('borderless','windowed')
    first_person_fov=@(70..120 | ForEach-Object { [string]$_ }); panel_scale=@('75%','100%','125%','150%','200%')
    neural_rendering=$script:VodkaSwitch; neural_rendering_scale=@('100%','75%','50%','25%'); neural_rendering_style=@('natural','standard','cinematic'); neural_rendering_strength=@('100%','80%','60%','40%','20%'); neural_rendering_detail=@('100%','75%','50%','25%','0%'); neural_rendering_local_tone=@('0%','25%','50%','75%','100%'); frame_warp=$script:VodkaSwitch; frame_warp_reach=@('1.0','1.5','1.9','2.5','3.0','4.0'); rain_fix=$script:VodkaSwitch
    neural_rendering_passes=@('1x','2x','3x'); neural_rendering_preset=@('auto','A','B'); neural_rendering_skin_detail=@('auto','0%','25%','50%','75%','100%'); neural_rendering_auto_mask=$script:VodkaSwitch
    # DualSense settings, read from the option table of engine 0.9.2.
    controller_connection=@('auto','bluetooth','usb'); controller_cop_scanner=$script:VodkaSwitch; controller_haptics_boost=@('off','low','medium','high','max')
    controller_light_bar=$script:VodkaSwitch; controller_light_bar_color=@('blue','red','amber','magenta','green','purple','white'); controller_light_bar_jason=@('blue','red','amber','magenta','green','purple','white')
    controller_light_bar_lucia=@('blue','red','amber','magenta','green','purple','white'); controller_mute_button=@('off','controller speaker'); controller_speaker=@('off','on','both')
    controller_speaker_phone=$script:VodkaSwitch; controller_speaker_volume=@('1','2','3','4','5','6','7','8','9','10'); controller_swipe_down=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click')
    controller_swipe_down_hold=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click'); controller_swipe_left=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click'); controller_swipe_left_hold=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click')
    controller_swipe_right=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click'); controller_swipe_right_hold=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click'); controller_swipe_up=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click')
    controller_swipe_up_hold=@('off','cross','circle','square','triangle','L1','R1','L2','R2','L3','R3','d-pad up','d-pad down','d-pad left','d-pad right','options','touchpad click'); controller_touchpad=@('off','map','swipes','map and swipes'); controller_touchpad_invert=$script:VodkaSwitch
    controller_touchpad_sensitivity=@('1','2','3','4','5','6','7','8','9','10'); controller_trigger_aim=@('off','1','2','3','4','5','6','7','8','9','10','11','12','13','14','15','16','17','18','19','20'); controller_trigger_brake=@('off','1','2','3','4','5','6','7','8','9','10','11','12','13','14','15','16','17','18','19','20')
    controller_trigger_gas=@('off','1','2','3','4','5','6','7','8','9','10','11','12','13','14','15','16','17','18','19','20'); controller_trigger_shoot=@('off','1','2','3','4','5','6','7','8','9','10','11','12','13','14','15','16','17','18','19','20'); controller_trigger_stiffness=@('off','1','2','3','4','5','6','7','8','9','10')
    controller_trigger_strength=@('off','1','2','3','4','5','6','7','8','9','10','11','12','13','14','15','16','17','18','19','20'); controller_vibration_strength=@('off','1','2','3','4','5','6','7','8','9','10'); controller_wanted_stars=$script:VodkaSwitch
    raw_reflections=$script:VodkaSwitch; full_reflections=$script:VodkaSwitch; anisotropic_filtering=$script:VodkaSwitch
    texture_sharpness=@('sharp','soft','off'); color_filter=@('0%','25%','50%','75%','100%')
    scaling_mode=@('1/1','1/2','2/3','3/4','4/5','5/6','7/8','9/10','11/12','14/15','29/30'); taa=@('0','1','2')
    motion_blur_limit=@('4','8','12','16','24','32'); motion_blur_scale=@('0.25','0.5','0.75','1','1.5','2')
    gamma=@(0..30 | ForEach-Object { [string]$_ }); sync_interval=@('1','2','3','4')
}
# Every field of the title the engine 0.7.6 exposes on its Untested page, generated from its source.
$script:VodkaUntestedKeys = [ordered]@{
    desired_fps=@('30','40','60')
    directional_shadow_quality=@('low','medium','high','ultra')
    global_illumination_quality=@('low','medium','high','ultra')
    graphics_quality_preset=@('0','1','2','3')
    lighting_quality=@('low','medium','high','ultra')
    local_shadow_quality=@('low','medium','high','ultra')
    mirror_quality=@('low','medium','high','ultra')
    particle_quality=@('low','medium','high','ultra')
    reflection_quality=@('low','medium','high','ultra')
    subsurface_scatter_quality=@('low','medium','high','ultra')
    tessellation=@('low','medium','high','ultra')
    texture_quality=@('low','medium','high','ultra')
    volumetrics_quality=@('low','medium','high','ultra')
    water_quality=@('low','medium','high','ultra')
    async_compute_enabled=@('off','on')
    alpha_transmission=@('low','medium','high','ultra')
    bvh_quality=@('low','medium','high','ultra')
    damage_models_enabled=@('off','on')
    decal_quality=@('low','medium','high','ultra')
    decoration_resolution_shift=@('0','1','2','3')
    deepsurface_quality=@('low','medium','high','ultra')
    directional_screen_space_shadow_quality=@('0','1','2','3')
    fur_display_quality=@('low','medium','high','ultra')
    grass_lod=@('0.25','0.5','0.75','1','1.5','2','4')
    hair_gpu_memory_budget=@('low','medium','high','ultra')
    hair_simulation_quality=@('low','medium','high','ultra')
    lod_scale=@('0.25','0.5','0.75','1','1.5','2','4')
    tex_lod_scale_global=@('0.25','0.5','0.75','1','1.5','2','4')
    tex_lod_scale_mat_high=@('0.0625','0.125','0.1875','0.25','0.375','0.5','1')
    tex_lod_scale_mat_med=@('0.125','0.25','0.375','0.5','0.75','1','2')
    tex_lod_scale_mat_low=@('0.25','0.5','0.75','1','1.5','2','4')
    tex_lod_scale_buildings=@('0.25','0.5','0.75','1','1.5','2','4')
    tex_lod_scale_objects=@('0.25','0.5','0.75','1','1.5','2','4')
    tex_lod_scale_hd=@('0.25','0.5','0.75','1','1.5','2','4')
    tex_lod_scale_orphan_hd=@('0.25','0.5','0.75','1','1.5','2','4')
    tex_lod_scale_lod=@('0.5','1','1.5','2','3','4','8')
    tex_lod_scale_slod1=@('1','2','3','4','6','8','16')
    tex_lod_scale_slod2=@('2','4','6','8','12','16','32')
    tex_lod_scale_slod3=@('4','8','12','16','24','32','64')
    tex_lod_scale_slod4=@('8','16','24','32','48','64','128')
    small_cull_threshold=@('0','0.5','1','2','4')
    max_tex_upgrades_per_frame=@('1','2','5','10','20','40')
    texture_streaming_quality=@('low','medium','high','ultra')
    lens_flares_screen_res_div_exponent=@('0','1','2','3','4')
    ped_max_texture_quality=@('low','medium','high','ultra')
    ped_prop_max_texture_quality=@('low','medium','high','ultra')
    pom_quality=@('low','medium','high','ultra')
    rt_directional_shadows=@('low','medium','high','ultra')
    rt_local_shadows=@('low','medium','high','ultra')
    rt_lod_light_shadows=@('off','on')
    rt_dynamic_shadows=@('off','on')
    shadow_alpha_shadow_quality=@('low','medium','high','ultra')
    shadow_alpha_tinted_shadows=@('off','on')
    shadow_grass_shadows=@('low','medium','high','ultra')
    shadow_long_shadows=@('off','on')
    shadow_particle_shadows=@('off','on')
    shadow_soft_shadows=@('low','medium','high','ultra')
    sharpen_intensity=@('0','0.25','0.5','0.75','1','1.25','1.5','2')
    ssro_sample_count=@('1','2','4','8')
    transfer_queues_enabled=@('off','on')
    tree_quality=@('low','medium','high','ultra')
    tree_tessellation_enabled=@('off','on')
    imposter_quality=@('low','medium','high','ultra')
    vehicle_lod_bias=@('-1','-0.5','0','0.5','1')
    vehicle_max_texture_quality=@('low','medium','high','ultra')
    vehicle_hd_count=@('0','1','2','3','4','6','8')
    volumetrics_lighting_quality=@('low','medium','high','ultra')
    volumetrics_raymarch_resolution_unclamped=@('off','on')
    water_lighting_quality=@('low','medium','high','ultra')
    water_reflection_res_x=@('256','512','1024','2048')
    water_reflection_res_y=@('128','256','512','1024')
    water_reflection_ssr=@('off','on')
    water_simulation_quality=@('low','medium','high','ultra')
    water_surface_wave_sim_quality=@('low','medium','high','ultra')
    water_tessellation_quality=@('low','medium','high','ultra')
    weapon_max_texture_quality=@('low','medium','high','ultra')
    world_height_shadow_quality=@('0','1','2','3')
    map_msaa=@('off','on')
    vrs_enabled=@('off','on')
    timecycle_quality=@('low','medium','high','ultra')
    manual_mip_bias=@('-2','-1','-0.5','0','0.5','1')
}
# Label, description and when a change applies, as the engine 0.7.6 names them (Now = at once, Reset = renderer rebuilt).
$script:VodkaUntestedInfo = @{
    desired_fps=@('Desired frame rate','A frame rate the title keeps beside the cap; no reader of it was found.','Now')
    directional_shadow_quality=@('Sun shadow quality','Quality of the sun''s shadows.','Reset')
    global_illumination_quality=@('Global illumination quality','Quality of the global illumination.','Reset')
    graphics_quality_preset=@('Graphics quality preset','The title''s graphics preset number; no reader of it was found.','Now')
    lighting_quality=@('Lighting quality','Quality of the lighting.','Now')
    local_shadow_quality=@('Local shadow quality','Quality of the shadows of local lights.','Reset')
    mirror_quality=@('Mirror quality','Quality of mirror reflections.','Reset')
    particle_quality=@('Particle quality','Quality of particles.','Now')
    reflection_quality=@('Reflection quality','Quality of reflections.','Start')
    subsurface_scatter_quality=@('Subsurface scattering','Quality of subsurface scattering (skin and the like).','Reset')
    tessellation=@('Tessellation','Tessellation level.','Now')
    texture_quality=@('Texture quality','Texture quality; no reader of it was found.','Now')
    volumetrics_quality=@('Volumetrics quality','Quality of volumetric effects (fog, light shafts).','Now')
    water_quality=@('Water quality','Quality of water.','Now')
    async_compute_enabled=@('Asynchronous compute','Lets the title run work on its asynchronous compute queue.','Now')
    alpha_transmission=@('Light through thin surfaces','Quality of light through thin surfaces (leaves, cloth).','Now')
    bvh_quality=@('Ray-tracing structure quality','Quality of the ray-tracing structures.','Now')
    damage_models_enabled=@('Damage models','Damage models of vehicles and objects.','Now')
    decal_quality=@('Decal quality','Quality of decals.','Now')
    decoration_resolution_shift=@('Decoration texture shift','Resolution of decoration textures, as a power-of-two shift down.','Reset')
    deepsurface_quality=@('Deep surface quality','Quality of deep surfaces (snow, mud, sand that deforms).','Reset')
    directional_screen_space_shadow_quality=@('Sun screen-space shadows','Quality of the sun''s screen-space shadows.','Now')
    fur_display_quality=@('Fur display quality','Quality of fur.','Now')
    grass_lod=@('Grass detail distance','Distance scale of grass detail.','Now')
    hair_gpu_memory_budget=@('Hair memory budget','Memory budget of hair on the card.','Now')
    hair_simulation_quality=@('Hair simulation quality','Quality of the hair simulation.','Now')
    lod_scale=@('Object detail distance','Distance scale of object detail.','Now')
    tex_lod_scale_global=@('Texture distance, all','Texture detail distance scale, all textures.','Now')
    tex_lod_scale_mat_high=@('Texture distance, high mat.','Texture detail distance scale, high-detail materials.','Now')
    tex_lod_scale_mat_med=@('Texture distance, medium mat.','Texture detail distance scale, medium-detail materials.','Now')
    tex_lod_scale_mat_low=@('Texture distance, low mat.','Texture detail distance scale, low-detail materials.','Now')
    tex_lod_scale_buildings=@('Texture distance, buildings','Texture detail distance scale, buildings.','Now')
    tex_lod_scale_objects=@('Texture distance, objects','Texture detail distance scale, objects.','Now')
    tex_lod_scale_hd=@('Texture distance, HD models','Texture detail distance scale, high-detail models.','Now')
    tex_lod_scale_orphan_hd=@('Texture distance, lone HD','Texture detail distance scale, high-detail models without a parent.','Now')
    tex_lod_scale_lod=@('Texture distance, distant','Texture detail distance scale, distant models.','Now')
    tex_lod_scale_slod1=@('Texture distance, far 1','Texture detail distance scale, far models, level 1.','Now')
    tex_lod_scale_slod2=@('Texture distance, far 2','Texture detail distance scale, far models, level 2.','Now')
    tex_lod_scale_slod3=@('Texture distance, far 3','Texture detail distance scale, far models, level 3.','Now')
    tex_lod_scale_slod4=@('Texture distance, far 4','Texture detail distance scale, far models, level 4.','Now')
    small_cull_threshold=@('Small object cull size','Size under which small objects are not drawn.','Now')
    max_tex_upgrades_per_frame=@('Texture upgrades a frame','Texture detail upgrades the streamer makes a frame at most.','Now')
    texture_streaming_quality=@('Texture streaming quality','Quality of texture streaming.','Now')
    lens_flares_screen_res_div_exponent=@('Lens flare resolution shift','Resolution of lens flares, as a power-of-two division of the screen.','Now')
    ped_max_texture_quality=@('People texture limit','Highest texture quality of people.','Now')
    ped_prop_max_texture_quality=@('People props texture limit','Highest texture quality of people''s props.','Now')
    pom_quality=@('Parallax occlusion quality','Quality of parallax occlusion mapping.','Now')
    rt_directional_shadows=@('Ray-traced sun shadows','Ray-traced shadows of the sun.','Now')
    rt_local_shadows=@('Ray-traced local shadows','Ray-traced shadows of local lights.','Now')
    rt_lod_light_shadows=@('Ray-traced distant lights','Ray-traced shadows of distant lights.','Now')
    rt_dynamic_shadows=@('Ray-traced moving shadows','Ray-traced shadows of moving objects.','Now')
    shadow_alpha_shadow_quality=@('See-through shadow quality','Quality of shadows of see-through surfaces.','Now')
    shadow_alpha_tinted_shadows=@('Tinted see-through shadows','Tinted shadows of see-through surfaces.','Now')
    shadow_grass_shadows=@('Grass shadows','Quality of grass shadows.','Now')
    shadow_long_shadows=@('Long shadows','Long shadows.','Now')
    shadow_particle_shadows=@('Particle shadows','Shadows of particles.','Now')
    shadow_soft_shadows=@('Soft shadows','Soft shadows.','Reset')
    sharpen_intensity=@('Sharpening strength (adv.)','A second sharpening strength, of the advanced part; no reader of it was found.','Now')
    ssro_sample_count=@('Screen-space samples','Samples of the screen-space reflection and occlusion.','Now')
    transfer_queues_enabled=@('Transfer queues','Lets the title use its transfer queues.','Now')
    tree_quality=@('Tree quality','Quality of trees.','Now')
    tree_tessellation_enabled=@('Tree tessellation','Tessellation of trees.','Now')
    imposter_quality=@('Imposter quality','Quality of imposters (flat stand-ins for distant objects).','Now')
    vehicle_lod_bias=@('Vehicle detail bias','Detail bias of vehicles.','Now')
    vehicle_max_texture_quality=@('Vehicle texture limit','Highest texture quality of vehicles.','Now')
    vehicle_hd_count=@('High-detail vehicles','Vehicles in high detail at once.','Now')
    volumetrics_lighting_quality=@('Volumetric lighting quality','Quality of the lighting of volumetric effects.','Reset')
    volumetrics_raymarch_resolution_unclamped=@('Volumetric full resolution','Ray marching of volumetric effects at an unclamped resolution.','Reset')
    water_lighting_quality=@('Water lighting quality','Quality of the lighting of water.','Reset')
    water_reflection_res_x=@('Water reflection width','Width of the water reflection.','Now')
    water_reflection_res_y=@('Water reflection height','Height of the water reflection.','Now')
    water_reflection_ssr=@('Water screen-space reflection','Screen-space reflections on water.','Now')
    water_simulation_quality=@('Water simulation quality','Quality of the water simulation.','Reset')
    water_surface_wave_sim_quality=@('Water wave simulation','Quality of the water surface wave simulation.','Now')
    water_tessellation_quality=@('Water tessellation','Tessellation of water.','Now')
    weapon_max_texture_quality=@('Weapon texture limit','Highest texture quality of weapons.','Now')
    world_height_shadow_quality=@('Height-map shadow quality','Quality of the world height-map shadows.','Now')
    map_msaa=@('Map multisampling','Multisampling of the map.','Now')
    vrs_enabled=@('Variable-rate shading','Variable-rate shading.','Now')
    timecycle_quality=@('Time-of-day quality','Quality of the time-of-day effects.','Now')
    manual_mip_bias=@('Texture level bias','Texture level bias added by hand (below 0 sharper, above 0 blurrier).','Now')
}
# Keys an older Nebula (or an older layer's template) wrote that the engine 0.7.6 does not know: converted by Get-LegacyConversion.
$script:VodkaObsoleteKeys = @('ray_tracing','graphics','fullscreen','memory_saver','prompts')
# Render scale of each upscaler mode in the engine 0.7.6 (rounded to 16-pixel tiles by the engine).
# Nebula launch options shown as lists (stored in runtime-config.json, not in settings.ini).
$script:LaunchComboKeys = @('console','resolution','subrenderWorkers','dlssPreset','shaderPrepMode','perfOverlayMode','rt','gamePriority','mipBias','vramReserveMb','dsInput','mfgMultiplier','nrLook','anisotropy','weatherMode')
# The four compute shaders the engine 0.7.6 binds directly. Each needs its four binding files beside its .dxil:
# the 0.7.1 updater skipped them, and the engine then falls back to translated shaders (release notes v0.7.2).
$script:VodkaBoundShaders = @('2dc364df5d3278b8','34fb51b8a0312e82','940c2635dc1312f4','f0c91b4d2578f5bf')
$script:VodkaBindingExtensions = @('cbvs','srvs','tsrvs','tuavs')
$script:LaunchToggleKeys = @('asyncCompute','lazyPipelines','vsync','allowTearing','perfOverlay','autoMinimize','ultrawide','weatherFix','skipIntro','useMfgUnlocker','recordPriority','textureAtCache','parachuteGuard','gpuCrashDiagnostics','batchDetile','scopedBarriers','rainFix','heapDirect','fpsCounter','adaptiveMipLimits','dstoragePriorityMatch','instanceListGuard','reflectionStripeFix','gpuTimes')
$script:UpscalerScale = @{ 'native'=1.0; 'ultra quality'=0.77; 'quality'=(2.0/3.0); 'balanced'=0.58; 'performance'=0.5; 'ultra performance'=(1.0/3.0) }

function Test-VodkaValue([string]$Key,[string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -eq 'default') { return $true }
    $allowed = $null
    if ($script:VodkaPictureKeys.Contains($Key)) { $allowed = $script:VodkaPictureKeys[$Key] }
    elseif ($script:VodkaUntestedKeys.Contains($Key)) { $allowed = $script:VodkaUntestedKeys[$Key] }
    else { return $false }
    $trimmed = $Value.Trim()
    if (@($allowed) -contains $trimmed) { return $true }
    $number = 0.0
    if (-not [double]::TryParse($trimmed,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$number)) { return $false }
    foreach ($choice in @($allowed)) {
        $text = [string]$choice; $n = 0.0
        $isPercent = $text.EndsWith('%')
        if (-not [double]::TryParse($text.TrimEnd('%'),[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$n)) { continue }
        if ($isPercent) { $n = $n / 100.0 }
        if ([Math]::Abs($n - $number) -lt 0.0001) { return $true }
    }
    return $false
}

# What Nebula does with values the engine would ignore, instead of letting them drop: the old layer's keys
# (ray_tracing, graphics, fullscreen) become the the engine 0.7.6 settings that do the same thing, and an invalid
# upscaler / frame generation becomes the closest valid one. Env = applied at launch without touching the
# file (a the engine variable wins over settings.ini); Edits = what « Convertir » writes into the file.
function Get-LegacyConversion([hashtable]$Ini) {
    $hw = $script:HardwareProfile
    $edits = [ordered]@{}; $environment = [ordered]@{}; $notes = New-Object 'System.Collections.Generic.List[string]'; $rt = $null
    $isUnset = { param($k) $v = [string]$Ini[$k]; [string]::IsNullOrWhiteSpace($v) -or $v -eq 'default' }
    $up = [string]$Ini.upscaler
    if (-not [string]::IsNullOrWhiteSpace($up) -and -not (Test-VodkaValue 'upscaler' $up)) {
        $target = if ($hw.IsNvidiaRtx -and $hw.HasDlss) { 'dlss' } elseif ($hw.HasFsr) { 'fsr' } else { 'off' }
        $edits.upscaler = $target; $environment.LARP_UPSCALER = $target
        [void]$notes.Add("upscaler = $up → $target (actif dès le lancement)")
    }
    $fg = [string]$Ini.frame_generation
    if (-not [string]::IsNullOrWhiteSpace($fg) -and -not (Test-VodkaValue 'frame_generation' $fg)) {
        $edits.frame_generation = '4x'; $environment.LARP_FRAME_GENERATION = '4x'
        [void]$notes.Add("frame_generation = $fg → 4x (le maximum de Nebula Engine)")
    }
    # A cap outside the engine's list is ignored and the game stays at 30 real frames. 120 is in the list (logs of 2026-12-22:
    # « applied live frame_rate setting fps=120 »); the engine asks for LARP_FRAME_RATE above 60, sent at launch.
    $cap = [string]$Ini.frame_rate; $n = 0
    if ([int]::TryParse($cap,[ref]$n) -and $n -gt 0 -and -not (Test-VodkaValue 'frame_rate' $cap)) {
        $target = $(if ($n -ge 50) { '60' } elseif ($n -ge 35) { '40' } elseif ($n -ge 25) { '30' } else { '20' })
        $edits.frame_rate = $target; $environment.LARP_FRAME_RATE = $target
        [void]$notes.Add("frame_rate = $cap → $target (sinon le moteur plafonne à 30)")
    }
    if ($cap.Trim() -eq '120') { $environment.LARP_FRAME_RATE = '120' }
    switch ([string]$Ini.ray_tracing) {
        'off' { $rt = 'off'; [void]$notes.Add('ray_tracing = off → ray tracing coupé (LARP_RT=off)') }
        'full' { $rt = 'hardware'; [void]$notes.Add('ray_tracing = full → ray tracing matériel (LARP_RT=hardware)') }
        'reduced' {
            foreach ($pair in @(@('rt_directional_shadows','low'),@('rt_local_shadows','low'),@('rt_dynamic_shadows','off'),@('rt_lod_light_shadows','off'))) { if (& $isUnset $pair[0]) { $edits[$pair[0]] = $pair[1] } }
            [void]$notes.Add('ray_tracing = reduced → ombres RT allégées (rt_directional_shadows / rt_local_shadows bas, ombres RT mobiles et lointaines coupées)')
        }
    }
    if ([string]$Ini.graphics -eq 'ultra') {
        foreach ($key in @('reflection_quality','directional_shadow_quality','local_shadow_quality','volumetrics_quality','water_quality','particle_quality','global_illumination_quality','lighting_quality')) { if (& $isUnset $key) { $edits[$key] = 'ultra' } }
        $rt = 'hardware'; [void]$notes.Add('graphics = ultra → qualités du jeu en ultra + ray tracing matériel')
    }
    switch ([string]$Ini.fullscreen) {
        'on' { if (& $isUnset 'display_mode') { $edits.display_mode = 'borderless'; $environment.LARP_DISPLAY_MODE = 'borderless' }; [void]$notes.Add('fullscreen = on → fenêtre sans bordure plein écran') }
        'off' { if (& $isUnset 'display_mode') { $edits.display_mode = 'windowed'; $environment.LARP_DISPLAY_MODE = 'windowed' }; [void]$notes.Add('fullscreen = off → fenêtré') }
    }
    if ([string]$Ini.memory_saver -in @('on','auto')) { [void]$notes.Add('memory_saver : pas d''équivalent dans Nebula Engine Beta, qui rend la VRAM plus tôt quand elle dépasse le budget et garde moins de pages sous 16 Go de RAM. Pour la VRAM, utilise la réserve VRAM / le garde-fou 8 Go de Nebula.') }
    if ([string]$Ini.prompts -notin @('','default')) { [void]$notes.Add('prompts : Nebula Engine garde les icônes de boutons du jeu; ligne mise en commentaire.') }
    return [pscustomobject]@{ Edits=$edits; Environment=$environment; Rt=$rt; Notes=$notes; Needed=[bool]($edits.Count -gt 0 -or $null -ne $rt -or @($script:VodkaObsoleteKeys | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$Ini[$_]) -and [string]$Ini[$_] -ne 'default' }).Count -gt 0) }
}

# Writes the conversion into settings.ini (after a copy of the file) and the launch config.
function Convert-LegacyVodkaSettings {
    if ((Get-GameProcess).Count -gt 0) { Message 'Le jeu tourne encore. Termine ta session avant de convertir.' 'Session en cours' 'Warning'; return }
    $plan = Get-LegacyConversion (Read-Ini $script:SettingsPath)
    New-Item -ItemType Directory -Path $script:ConfigBackupPath -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    if (Test-Path -LiteralPath $script:SettingsPath) { Copy-Item -LiteralPath $script:SettingsPath -Destination (Join-Path $script:ConfigBackupPath "settings-avant-conversion-$stamp.ini") }
    $values = @{}; foreach ($key in $plan.Edits.Keys) { $values[$key] = [string]$plan.Edits[$key] }
    Write-PictureIni $values
    if ($null -ne $plan.Rt) {
        Copy-Item -LiteralPath $script:ConfigPath -Destination (Join-Path $script:ConfigBackupPath "launcher-config-avant-conversion-$stamp.json")
        $script:Config.launch.rt = $plan.Rt; Save-Json $script:ConfigPath $script:Config
    }
    $script:Ini = Read-Ini $script:SettingsPath
    Message ('Conversion faite (copie : config-backups\settings-avant-conversion-' + $stamp + '.ini).' + [Environment]::NewLine + '• ' + ($plan.Notes -join ([Environment]::NewLine + '• '))) 'Réglages convertis' 'Information'
    Set-Page 'home'
}

# The bound compute shaders of the engine 0.7.6 whose binding files are missing (see $script:VodkaBoundShaders).
function Get-ShaderReplaceHealth {
    $dir = Join-Path $script:CoreRoot 'shader-replace'
    $missing = New-Object 'System.Collections.Generic.List[string]'
    $version = [version]'0.0.0'; [void][version]::TryParse([string]$script:VodkaVersion,[ref]$version)
    if ($version -ge [version]'0.7.2' -and (Test-Path -LiteralPath $dir)) {
        foreach ($hash in $script:VodkaBoundShaders) {
            if (-not (Test-Path -LiteralPath (Join-Path $dir "$hash.compute.dxil"))) { continue }
            foreach ($ext in $script:VodkaBindingExtensions) { $name = "$hash.compute.$ext"; if (-not (Test-Path -LiteralPath (Join-Path $dir $name))) { [void]$missing.Add($name) } }
        }
    }
    return [pscustomobject]@{ Directory=$dir; Missing=$missing; Version=$version }
}

# Restores missing shader-replace files from the engine copy kept on this PC. Nothing is downloaded.
# Nothing already present is replaced.
function Repair-ShaderReplace {
    $health = Get-ShaderReplaceHealth
    if ($health.Missing.Count -eq 0) { Message 'Les shaders optimisés de Nebula Engine sont complets.' 'Shaders' 'Information'; return }
    try {
        # Only from the copy kept with the engine in use: another engine's files are not the same.
        $active = @(Get-EngineChoices | Where-Object Active)[0]; $added = 0
        if ($null -ne $active) {
            foreach ($name in $health.Missing) {
                $source = Join-Path $active.Folder (Join-Path 'shader-replace' $name); $target = Join-Path $health.Directory $name
                if ((Test-Path -LiteralPath $source -PathType Leaf) -and -not (Test-Path -LiteralPath $target)) { Copy-Item -LiteralPath $source -Destination $target -ErrorAction Stop; $added++ }
            }
        }
        Write-NebulaLog ("Shaders Nebula réparés : $added fichier(s) sur " + $health.Missing.Count + ' depuis la copie locale du moteur.')
        if ($added -eq 0) { Message 'La copie locale de ce moteur ne contient pas les fichiers manquants. Rien n''a été changé.' 'Shaders' 'Warning' }
        else { Message ("$added fichier(s) remis depuis la copie du moteur gardée sur ton PC.") 'Shaders réparés' 'Information' }
    } catch { Message ('Réparation impossible : ' + $_.Exception.Message) 'Shaders' 'Error' }
}

# the engine's F9 / F10 / pipeline banner take the launcher palette from LARP_OVERLAY_THEME (preset;token=#hex).
function Get-OverlayThemeEnv {
    # Ember theme: the engine's own "ember" preset (launcher/src/theme.css), so F9 / F10 match the launcher.
    if ($script:UiTheme -eq 'ember') { return 'ember;bg=#0C0B0A;bg-elevated=#141210;surface=#1C1917;surface-hover=#26221F;border=#2A2522;border-strong=#433B35;fg=#F5F2EE;fg-muted=#A89F96;fg-subtle=#736A62;accent=#F97316;accent-fg=#140900;ok=#4ADE80;warn=#FBBF24;danger=#F87171' }
    return 'nebula;bg=#090713;bg-elevated=#110C20;surface=#1B1430;surface-hover=#291E45;border=#30234D;border-strong=#574080;fg=#F7F2FF;fg-muted=#C0B3D8;fg-subtle=#8979A6;accent=#A879FF;accent-fg=#130A22;ok=#55E6C1;warn=#FFC36E;danger=#FF6E91'
}

# TrueKeys needs WM_INPUT on the game window: the the engine 0.7.6 launcher sets LARP_MOUSE_RAW_THREAD=0 when
# truekeys.ini is there and the FidelityFX loader differs from its backup (process/environment.rs).
function Test-TrueKeysInstalled([string]$GameDir) {
    if ([string]::IsNullOrWhiteSpace($GameDir) -or -not (Test-Path -LiteralPath (Join-Path $GameDir 'truekeys.ini'))) { return $false }
    $original = Join-Path $GameDir 'amd_fidelityfx_loader_xbox_original.dll'; $active = Join-Path $GameDir 'amd_fidelityfx_loader_xbox.dll'
    if (-not (Test-Path -LiteralPath $original) -or -not (Test-Path -LiteralPath $active)) { return $false }
    try { return ((Get-FileHash -LiteralPath $original).Hash -ne (Get-FileHash -LiteralPath $active).Hash) } catch { return $false }
}

# The values of the current settings file that the engine 0.7.6 ignores: unknown keys and invalid values.
function Get-InvalidVodkaSettings {
    $problems = New-Object 'System.Collections.Generic.List[string]'
    foreach ($key in @($script:Ini.Keys | Sort-Object)) {
        $value = [string]$script:Ini[$key]
        if ($script:VodkaObsoleteKeys -contains $key) { if ($value -ne 'default') { [void]$problems.Add("$key = $value (clé inconnue de Nebula Engine : Nebula la convertit)") }; continue }
        if (-not ($script:VodkaPictureKeys.Contains($key) -or $script:VodkaUntestedKeys.Contains($key))) { continue }
        if (-not (Test-VodkaValue $key $value)) { [void]$problems.Add("$key = $value (valeur refusée par Nebula Engine : Nebula la remplace)") }
    }
    return ,$problems
}

function Read-VodkaConfig {
    New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
    $sourceConfig = if (Test-Path -LiteralPath $script:ConfigPath) { $script:ConfigPath } elseif (Test-Path -LiteralPath $script:LegacyConfigPath) { $script:LegacyConfigPath } else { $null }
    $script:ConfigIsNewInstall = -not [bool]$sourceConfig
    if ($sourceConfig) {
        try { $script:Config = Get-Content -LiteralPath $sourceConfig -Raw | ConvertFrom-Json }
        catch {
            $script:Config = $null
            $script:ConfigLoadWarning = $_.Exception.Message
            if ($sourceConfig -eq $script:ConfigPath) {
                $corruptDir = Join-Path $script:AppDataPath 'config-backups'
                New-Item -ItemType Directory -Path $corruptDir -Force | Out-Null
                Copy-Item -LiteralPath $sourceConfig -Destination (Join-Path $corruptDir ('runtime-config-corrupt-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json'))
            }
        }
    } else { $script:Config = $null }

    if ($null -eq $script:Config) {
        $gameDir = Select-GameDirectory
        $dataDir = Join-Path $script:AppDataPath 'game-data'
        $script:Config = [pscustomobject]@{
            paths = [pscustomobject]@{ gameDir=$gameDir; dataDir=$dataDir; cacheDir=(Join-Path $script:AppDataPath 'cache'); bindings=(Join-Path $dataDir 'bindings.ini'); larpExe=(Join-Path $script:RuntimeRoot 'vodka.exe') }
        launch = [pscustomobject]@{ console='series-s'; resolution='default'; subrenderWorkers=5; asyncCompute=$false; lazyPipelines=$false; shaderPrepMode='balanced'; vsync=$false; allowTearing=$true; perfOverlay=$true; perfOverlayMode='medium'; autoMinimize=$true; ultrawide=$false; weatherFix=$false; skipIntro=$false; useMfgUnlocker=$false; dlssPreset='default'; rt='hardware' }
        }
    }
    if ($null -eq $script:Config.paths) { $script:Config | Add-Member -NotePropertyName paths -NotePropertyValue ([pscustomobject]@{}) -Force }
    if ($null -eq $script:Config.launch) { $script:Config | Add-Member -NotePropertyName launch -NotePropertyValue ([pscustomobject]@{}) -Force }
    $gameDir = [string]$script:Config.paths.gameDir
    if ([string]::IsNullOrWhiteSpace($gameDir) -or -not (Test-Path -LiteralPath (Join-Path $gameDir 'game_scarlett_master.exe'))) {
        $gameDir = Select-GameDirectory
        $script:Config.paths | Add-Member -NotePropertyName gameDir -NotePropertyValue $gameDir -Force
    }
    $dataDir = [string]$script:Config.paths.dataDir
    if ([string]::IsNullOrWhiteSpace($dataDir)) { $dataDir = Join-Path $script:AppDataPath 'game-data'; $script:Config.paths | Add-Member -NotePropertyName dataDir -NotePropertyValue $dataDir -Force }
    if ([string]::IsNullOrWhiteSpace([string]$script:Config.paths.cacheDir)) { $script:Config.paths | Add-Member -NotePropertyName cacheDir -NotePropertyValue (Join-Path $script:AppDataPath 'cache') -Force }
    if ([string]::IsNullOrWhiteSpace([string]$script:Config.paths.bindings)) { $script:Config.paths | Add-Member -NotePropertyName bindings -NotePropertyValue (Join-Path $dataDir 'bindings.ini') -Force }
    $launchDefaults = [ordered]@{ fpsCounter=$true; mfgMultiplier='auto'; nrLook='nvidia'; weatherMode='fix'; anisotropy='auto'; console='series-s'; resolution='default'; subrenderWorkers=5; asyncCompute=$false; lazyPipelines=$false; shaderPrepMode='balanced'; vsync=$false; allowTearing=$true; perfOverlay=$true; perfOverlayMode='medium'; autoMinimize=$true; ultrawide=$false; weatherFix=$false; skipIntro=$false; useMfgUnlocker=$false; dlssPreset='default'; rt='hardware'; gamePriority='normal'; mipBias='default'; vramReserveMb=0; dsInput='auto'; recordPriority=$false; textureAtCache=$false; adaptiveMipLimits=$false; dstoragePriorityMatch=$false; instanceListGuard=$false; reflectionStripeFix=$false; gpuTimes=$false; parachuteGuard=$false; gpuCrashDiagnostics=$false; batchDetile=$false; scopedBarriers=$false; rainFix=$false; heapDirect=$false }
    foreach ($entry in $launchDefaults.GetEnumerator()) { if ($null -eq $script:Config.launch.PSObject.Properties[$entry.Key]) { $script:Config.launch | Add-Member -NotePropertyName $entry.Key -NotePropertyValue $entry.Value -Force } }
    if ([string]$script:Config.launch.dlssPreset -match '^[a-z]$') { $script:Config.launch.dlssPreset = ([string]$script:Config.launch.dlssPreset).ToUpperInvariant() }

    $script:CorePath = [string]$script:Config.paths.larpExe
    if ([string]::IsNullOrWhiteSpace($script:CorePath)) { $script:CorePath = Join-Path $script:RuntimeRoot 'vodka.exe' }
    if (-not (Test-Path -LiteralPath $script:CorePath -PathType Leaf)) {
        $kept = Install-NebulaRuntime
        # No engine on this PC: Nebula opens all the same, says so, and lets the player point to theirs.
        if ($kept) { $script:CorePath = $kept; $script:Config.paths | Add-Member -NotePropertyName larpExe -NotePropertyValue $kept -Force }
    }
    $script:ConfigPath = Join-Path $script:AppDataPath 'runtime-config.json'
    Save-Json $script:ConfigPath $script:Config
    $script:CoreRoot = Split-Path -Parent $script:CorePath
    $script:ModsRoot = Join-Path $script:CoreRoot 'mods'
    $script:GameExe = Join-Path ([string]$script:Config.paths.gameDir) 'game_scarlett_master.exe'
    $script:SettingsPath = Join-Path $script:Config.paths.dataDir '7952987A\settings.ini'
    $script:SaveRoot = Join-Path $script:Config.paths.dataDir '7952987A\saves'
    $script:Ini = Read-Ini $script:SettingsPath
    if ([string]$script:Config.launch.rt -notin @('hardware','off')) { $script:Config.launch.rt = 'hardware' }
    if ([string]$script:Config.launch.gamePriority -notin @('normal','abovenormal','high')) { $script:Config.launch.gamePriority = 'normal' }
    # mipBias may also hold a number written by the official the engine launcher (same field name): keep it.
    $mipNumber = 0.0
    $mipText = [string]$script:Config.launch.mipBias
    if ([string]::IsNullOrWhiteSpace($mipText)) { $script:Config.launch.mipBias = 'default' }
    elseif ($mipText -notin @('default','auto','auto-soft','0') -and -not [double]::TryParse($mipText,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$mipNumber)) { $script:Config.launch.mipBias = 'default' }
    if ([int]$script:Config.launch.vramReserveMb -notin @(0,1024,1536,2048)) { $script:Config.launch.vramReserveMb = 0 }
    # The engine's old launcher keeps its own data folder (settings.ini and saves). When it differs from
    # Nebula's, the game reads different settings and saves depending on the launcher used.
    $script:VodkaLauncherDataDir = $null
    if (Test-Path -LiteralPath $script:LegacyConfigPath) {
        try {
            $legacy = Get-Content -LiteralPath $script:LegacyConfigPath -Raw | ConvertFrom-Json
            $legacyData = [string]$legacy.paths.dataDir
            if (-not [string]::IsNullOrWhiteSpace($legacyData) -and (Test-Path -LiteralPath $legacyData -PathType Container)) { $script:VodkaLauncherDataDir = $legacyData }
        } catch { }
    }
    $script:DataDirDiverges = [bool]($script:VodkaLauncherDataDir -and ([IO.Path]::GetFullPath($script:VodkaLauncherDataDir).TrimEnd('\') -ine [IO.Path]::GetFullPath([string]$script:Config.paths.dataDir).TrimEnd('\')))
    $script:LocalSettings = [pscustomobject]@{modsEnabled=$true; modsDirectory=''}
    if(Test-Path -LiteralPath $script:LocalConfigPath) {
        try { $script:LocalSettings = Get-Content -LiteralPath $script:LocalConfigPath -Raw | ConvertFrom-Json } catch { }
    }
}

# Looks for game_scarlett_master.exe where people usually put the game: the official the engine launcher's
# own setting first, then Desktop, Downloads, Documents, Games folders and each fixed drive (2 levels).
function Find-GameDirectory {
    $exe = 'game_scarlett_master.exe'
    $candidates = New-Object 'System.Collections.Generic.List[string]'
    try { if (Test-Path -LiteralPath $script:LegacyConfigPath) { $g = [string](Get-Content -LiteralPath $script:LegacyConfigPath -Raw | ConvertFrom-Json).paths.gameDir; if ($g) { [void]$candidates.Add($g) } } } catch { }
    foreach ($candidate in $candidates) { if (Test-Path -LiteralPath (Join-Path $candidate $exe) -PathType Leaf) { return $candidate } }
    $roots = New-Object 'System.Collections.Generic.List[string]'
    foreach ($r in @([Environment]::GetFolderPath('Desktop'),(Join-Path $env:USERPROFILE 'Desktop'),(Join-Path $env:USERPROFILE 'OneDrive\Desktop'),(Join-Path $env:USERPROFILE 'Downloads'),[Environment]::GetFolderPath('MyDocuments'),(Join-Path $env:USERPROFILE 'Games'))) { if ($r -and (Test-Path -LiteralPath $r) -and -not $roots.Contains($r)) { [void]$roots.Add($r) } }
    try { foreach ($d in [IO.DriveInfo]::GetDrives()) { if ($d.DriveType -eq 'Fixed' -and $d.IsReady) { [void]$roots.Add($d.RootDirectory.FullName) } } } catch { }
    foreach ($root in $roots) {
        try {
            if (Test-Path -LiteralPath (Join-Path $root $exe) -PathType Leaf) { return $root }
            foreach ($a in [IO.Directory]::EnumerateDirectories($root)) {
                if ((Split-Path -Leaf $a) -match '^(Windows|Program Files.*|ProgramData|\$.*|System Volume Information|AppData)$') { continue }
                try {
                    if ([IO.File]::Exists((Join-Path $a $exe))) { return $a }
                    foreach ($b in [IO.Directory]::EnumerateDirectories($a)) { if ([IO.File]::Exists((Join-Path $b $exe))) { return $b } }
                } catch { }
            }
        } catch { }
    }
    return $null
}

function Select-GameDirectory {
    $found = Find-GameDirectory
    if ($found) { return $found }
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choisis le dossier de jeu contenant game_scarlett_master.exe. Nebula ne copie aucun fichier du jeu.'
    $dialog.ShowNewFolderButton = $false
    try {
        if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { throw 'Configuration annulée : choisis le dossier du jeu pour continuer.' }
        $selected = [string]$dialog.SelectedPath
        if (-not (Test-Path -LiteralPath (Join-Path $selected 'game_scarlett_master.exe') -PathType Leaf)) { throw 'Le dossier choisi ne contient pas game_scarlett_master.exe.' }
        return $selected
    } finally { $dialog.Dispose() }
}

function Get-FileSha256([string]$Path) {
    $stream = [System.IO.File]::OpenRead($Path)
    $algorithm = [System.Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-','') }
    finally { $stream.Dispose(); $algorithm.Dispose() }
}

function Install-NebulaRuntime {
    # The engine is built from its own source and kept on this PC: nothing is downloaded. When the path in the
    # settings no longer leads to it, look for an engine Nebula already has, checked against its engine.json.
    foreach ($card in @(Get-ChildItem -Path (Join-Path $script:RuntimeRoot '*\engines\*\engine.json') -File -ErrorAction SilentlyContinue | Sort-Object @{Expression={ $_.Directory.Name -eq 'nebula-1.1' };Descending=$true},@{Expression='LastWriteTime';Descending=$true})) {
        try {
            $about = Get-Content -LiteralPath $card.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $kept = Join-Path $card.DirectoryName 'vodka.exe'
            if (-not (Test-Path -LiteralPath $kept -PathType Leaf) -or (Get-FileSha256 $kept) -ine [string]$about.sha256) { continue }
            $core = Join-Path (Split-Path -Parent (Split-Path -Parent $card.DirectoryName)) 'vodka.exe'
            if (-not (Test-Path -LiteralPath $core -PathType Leaf)) { Copy-Item -LiteralPath $kept -Destination $core -ErrorAction Stop }
            return [string]$core
        } catch { continue }
    }
    # Nebula Engine Beta itself, wherever it was put, is used at once. Any other program is only proposed: a file
    # with an engine's name can be anything, so the player decides.
    $script:FoundEngine = $null
    foreach ($exe in @(Find-EngineOnPc)) {
        try { if ((Get-FileSha256 $exe) -ieq $script:MainEngineSha256) { Write-NebulaLog ('Nebula Engine Beta trouvé : ' + $exe); return [string]$exe } } catch { continue }
        if (-not $script:FoundEngine) { $script:FoundEngine = [string]$exe }
    }
    Write-NebulaLog $(if ($script:FoundEngine) { 'Moteur trouvé, proposé au joueur : ' + $script:FoundEngine } else { 'Aucun moteur trouvé sur ce PC : Nebula s''ouvre sans moteur.' })
    return $null
}

$script:MainEngineName = 'Nebula Engine Beta'
$script:MainEngineSha256 = 'B34C854436EF6C2704803A214B2587AB05BC8B6ED0FAC2EF4A004B9D8B4A3775'
# Complete engine folders in the usual places (three levels deep, a few seconds at most).
function Find-EngineOnPc {
    $names = @('vodka.exe','tequila.exe','larp.exe'); $watch = [Diagnostics.Stopwatch]::StartNew()
    $todo = New-Object 'System.Collections.Generic.Queue[object]'; $seen = @{}
    $roots = @([Environment]::GetFolderPath('Desktop'),(Join-Path $env:USERPROFILE 'Desktop'),(Join-Path $env:USERPROFILE 'Downloads'),[Environment]::GetFolderPath('MyDocuments'),$script:RuntimeRoot,(Join-Path $env:LOCALAPPDATA 'Programs'))
    if ($null -ne $script:Config -and $script:Config.paths.gameDir) { $roots += @([string]$script:Config.paths.gameDir,(Split-Path -Parent ([string]$script:Config.paths.gameDir))) }
    try { foreach ($d in [IO.DriveInfo]::GetDrives()) { if ($d.DriveType -eq 'Fixed' -and $d.IsReady) { $roots += $d.RootDirectory.FullName } } } catch { }
    foreach ($r in $roots) { if (-not [string]::IsNullOrWhiteSpace($r) -and [IO.Directory]::Exists($r)) { $todo.Enqueue(@($r,0)) } }
    while ($todo.Count -gt 0 -and $watch.ElapsedMilliseconds -lt 5000) {
        $item = $todo.Dequeue(); $folder = [string]$item[0]; $key = $folder.TrimEnd('\').ToLowerInvariant()
        if ($seen.ContainsKey($key)) { continue }; $seen[$key] = $true
        foreach ($n in $names) { $exe = Join-Path $folder $n; if ([IO.File]::Exists($exe) -and -not (Get-EngineFolderIssue $exe)) { $exe } }
        if ([int]$item[1] -ge 3) { continue }
        try { foreach ($sub in [IO.Directory]::EnumerateDirectories($folder)) { if ((Split-Path -Leaf $sub) -notmatch '^(Windows|Program Files.*|ProgramData|Users|\$.*|System Volume Information|AppData|node_modules|\..*|backup-.*)$') { $todo.Enqueue(@($sub,([int]$item[1] + 1))) } } } catch { }
    }
}

function Test-EnginePresent { return [bool](Test-Path -LiteralPath $script:CorePath -PathType Leaf) }

# What a folder needs to be an engine Nebula can start. Returns '' when it is complete, else what is missing.
function Get-EngineFolderIssue([string]$Exe) {
    if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) { return 'Ce fichier n''existe pas.' }
    if ((Split-Path -Leaf $Exe) -in @('game_scarlett_master.exe','NebulaLauncher.exe')) { return 'Ce fichier est le jeu ou le launcher, pas le moteur.' }
    $folder = Split-Path -Parent $Exe
    $missing = @(@('D3D12','shader-replace') | Where-Object { -not (Test-Path -LiteralPath (Join-Path $folder $_) -PathType Container) })
    if ($missing.Count -gt 0) { return 'Il manque à côté du moteur : ' + ($missing -join ', ') + '. Choisis le moteur dans son dossier complet, sans déplacer le fichier seul.' }
    return ''
}

# The player points to an engine already on this PC. Nothing is copied or downloaded.
function Select-EngineFile {
    $dialog = New-Object Microsoft.Win32.OpenFileDialog
    $dialog.Title = 'Choisis le programme du moteur, dans son dossier complet'
    $dialog.Filter = 'Programme du moteur|vodka.exe;tequila.exe;larp.exe'
    if (-not $dialog.ShowDialog($script:Window)) { return $false }
    return (Use-EngineFile $dialog.FileName)
}
function Use-EngineFile([string]$Exe) {
    $issue = Get-EngineFolderIssue $Exe
    if ($issue) { Message $issue 'Moteur' 'Warning'; return $false }
    $script:CorePath = $Exe; $script:FoundEngine = $null
    $script:Config.paths | Add-Member -NotePropertyName larpExe -NotePropertyValue $script:CorePath -Force
    Save-Json $script:ConfigPath $script:Config
    $script:CoreRoot = Split-Path -Parent $script:CorePath
    $script:ModsRoot = Join-Path $script:CoreRoot 'mods'
    $script:VodkaVersion = Get-VodkaVersion
    Write-NebulaLog ('Moteur choisi par le joueur : ' + $script:CorePath)
    Set-Page 'home'
    try { Initialize-LauncherState } catch { Write-NebulaLog ('État du launcher non affiché : ' + $_.Exception.Message) }
    return $true
}
$script:EngineMissingText = 'Nebula Engine Beta n''est pas sur ce PC. Le launcher ne le contient pas : il lui faut un moteur déjà présent, dans son dossier complet. En attendant, tu peux visiter le launcher.'
function New-EngineMissingCard {
    $p = Panel 18 '#FBBF24'; $p.Margin = [System.Windows.Thickness]::new(0,14,14,0); $v = New-Object System.Windows.Controls.StackPanel
    [void]$v.Children.Add((Txt 'Il manque le moteur du jeu' 17 '#FBBF24' 'Bold'))
    $d = Txt $script:EngineMissingText 13 '#F3F6FA'; $d.TextWrapping = 'Wrap'; $d.Margin = [System.Windows.Thickness]::new(0,6,0,0); [void]$v.Children.Add($d)
    if ($script:FoundEngine) {
        $f = Txt ('Nebula a trouvé un moteur ici : ' + $script:FoundEngine + '. Utilise-le seulement si tu sais d''où il vient.') 13 '#F3F6FA'; $f.TextWrapping = 'Wrap'; $f.Margin = [System.Windows.Thickness]::new(0,8,0,0); [void]$v.Children.Add($f)
        $u = Button 'Utiliser ce moteur' { [void](Use-EngineFile $script:FoundEngine) } $true; $u.HorizontalAlignment = 'Left'; $u.Margin = [System.Windows.Thickness]::new(0,12,0,0); [void]$v.Children.Add($u)
    }
    $b = Button 'Choisir mon moteur' { [void](Select-EngineFile) } (-not $script:FoundEngine); $b.HorizontalAlignment = 'Left'; $b.Margin = [System.Windows.Thickness]::new(0,12,0,0); [void]$v.Children.Add($b)
    $p.Child = $v; return $p
}

function Ensure-XeMfgRuntime {
    param([string]$GpuName)
    $script:XeMfgStatus = 'XeMFG non requis pour le GPU détecté.'
    if ($GpuName -notmatch '(?i)RTX\s*(20|30|40|50)\d{2}') { return }
    if (-not (Test-EnginePresent)) { $script:XeMfgStatus = 'XeMFG : en attente du moteur.'; return }

    $sourceRoot = Join-Path $script:CoreRoot 'xess'
    $targetRoot = Join-Path $script:CoreRoot 'mfg\RTXMFG-XeSS'
    $files = @(
        [pscustomobject]@{ Name='libxess_fg.dll'; Entry='bin/libxess_fg.dll'; Hash='EC5E0C65E075570C6EDE72618BB666D0BE0C2E10B2EA9762C0FE8CB8E375AB27' },
        [pscustomobject]@{ Name='libxell.dll'; Entry='bin/libxell.dll'; Hash='D2030DCD694FDA8F2EC7E044B13E6DB8F0B56D4BA9113A5EFAD334E3F3DED8C7' },
        [pscustomobject]@{ Name='LICENSE.txt'; Entry='LICENSE.txt'; Hash='784BE42C39A4A4D03CF85D88E15E59D75828FCA773CE45B8DBFFFBD7EAF208DF' }
    )
    $ready = $true
    foreach ($file in $files) {
        foreach ($folder in @($sourceRoot,$targetRoot)) {
            $path = Join-Path $folder $file.Name
            if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-FileSha256 $path) -ine $file.Hash) { $ready = $false }
        }
    }
    if ($ready) { $script:XeMfgStatus = 'XeMFG prêt — runtimes Intel vérifiés.'; return }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Nebula — préparation XeMFG'
    $form.Width = 560; $form.Height = 165; $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedDialog'; $form.ControlBox = $false; $form.TopMost = $true
    $label = New-Object System.Windows.Forms.Label
    $label.Left = 22; $label.Top = 20; $label.Width = 500; $label.Height = 48
    $label.Text = 'Récupération des runtimes XeSS officiels manquants pour XeMFG. Vérification SHA-256 avant installation.'
    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Left = 22; $bar.Top = 82; $bar.Width = 500; $bar.Height = 20; $bar.Style = 'Marquee'; $bar.MarqueeAnimationSpeed = 24
    [void]$form.Controls.Add($label); [void]$form.Controls.Add($bar)
    $worker = New-Object System.ComponentModel.BackgroundWorker
    $sourceRootForWork = $sourceRoot; $targetRootForWork = $targetRoot
    $work = {
        param($sender,$eventArgs)
        $stage = Join-Path ([IO.Path]::GetTempPath()) ('Nebula-XeMFG-' + [guid]::NewGuid().ToString('N'))
        $archive = $null; $zip = $null; $previousTls = [Net.ServicePointManager]::SecurityProtocol
        try {
            [Net.ServicePointManager]::SecurityProtocol = $previousTls -bor [Net.SecurityProtocolType]::Tls12
            [IO.Directory]::CreateDirectory($stage) | Out-Null
            $expectedArchiveHash = '88B8A373F30E33F3558A77A93E634F11B8132FC3047EA1A8EDEEAD32B8471990'
            $stagedFiles = @{}
            $sourceVerified = $true
            foreach ($file in $files) {
                $sourceFile = Join-Path $sourceRootForWork $file.Name
                if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf) -or (Get-FileSha256 $sourceFile) -ine $file.Hash) { $sourceVerified = $false }
                else { $stagedFiles[$file.Name] = $sourceFile }
            }
            if (-not $sourceVerified) {
                $stagedFiles = @{}
                $archive = Join-Path $stage 'XeSS_SDK_3.0.2.zip'
                Invoke-WebRequest -Uri 'https://github.com/intel/xess/releases/download/v3.0.2/XeSS_SDK_3.0.2.zip' -OutFile $archive -UseBasicParsing
                if ((Get-FileSha256 $archive) -ine $expectedArchiveHash) { throw 'Lʼarchive XeSS officielle ne correspond pas à son empreinte attendue.' }
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $zip = [IO.Compression.ZipFile]::OpenRead($archive)
                foreach ($file in $files) {
                    $entry = $zip.GetEntry($file.Entry)
                    if (-not $entry) { throw "Fichier manquant dans lʼarchive Intel : $($file.Entry)" }
                    $staged = Join-Path $stage $file.Name
                    $inputStream = $entry.Open(); $outputStream = [IO.File]::Create($staged)
                    try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose(); $inputStream.Dispose() }
                    if ((Get-FileSha256 $staged) -ine $file.Hash) { throw "Lʼempreinte du fichier Intel $($file.Name) ne correspond pas." }
                    $stagedFiles[$file.Name] = $staged
                }
            }
            foreach ($folder in @($sourceRootForWork,$targetRootForWork)) {
                [IO.Directory]::CreateDirectory($folder) | Out-Null
                foreach ($file in $files) {
                    $target = Join-Path $folder $file.Name
                    $part = $target + '.' + [guid]::NewGuid().ToString('N') + '.part'
                    try {
                        [IO.File]::Copy($stagedFiles[$file.Name],$part)
                        if ([IO.File]::Exists($target)) { [IO.File]::Replace($part,$target,[NullString]::Value) } else { [IO.File]::Move($part,$target) }
                    } finally { [IO.File]::Delete($part) }
                }
            }
            $eventArgs.Result = [pscustomobject]@{ Success=$true; Message='XeMFG prêt — DLL Intel et licence vérifiées.' }
        } catch {
            $eventArgs.Result = [pscustomobject]@{ Success=$false; Message=('XeMFG indisponible : ' + $_.Exception.Message) }
        } finally {
            if ($zip) { $zip.Dispose() }
            [Net.ServicePointManager]::SecurityProtocol = $previousTls
            if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }.GetNewClosure()
    $completed = {
        param($sender,$eventArgs)
        if ($eventArgs.Error) { $script:XeMfgStatus = 'XeMFG indisponible : ' + $eventArgs.Error.Exception.Message }
        elseif ($eventArgs.Result) { $script:XeMfgStatus = [string]$eventArgs.Result.Message }
        $form.Close()
    }.GetNewClosure()
    $worker.add_DoWork($work); $worker.add_RunWorkerCompleted($completed)
    $shown = { param($sender,$eventArgs) $worker.RunWorkerAsync() }.GetNewClosure()
    $form.add_Shown($shown)
    [System.Windows.Forms.Application]::Run($form)
    $worker.Dispose(); $form.Dispose()
}

# Engines kept side by side: <engine folder>\engines\<id>\ holds engine.json {name, version, note}, vodka.exe and the
# shader-replace files that go with it. The one in use is always <engine folder>\vodka.exe, told by its SHA-256, so
# paths, mods, caches and the user's settings stay the same whichever engine runs.
function Get-EngineChoices {
    $root = Join-Path $script:CoreRoot 'engines'
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { return @() }
    $live = $null; try { $live = (Get-FileHash -LiteralPath $script:CorePath -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
    $found = foreach ($dir in Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue) {
        $exe = Join-Path $dir.FullName 'vodka.exe'; $card = Join-Path $dir.FullName 'engine.json'
        if (-not (Test-Path -LiteralPath $exe -PathType Leaf) -or -not (Test-Path -LiteralPath $card -PathType Leaf)) { continue }
        try {
            $about = Get-Content -LiteralPath $card -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256 -ErrorAction Stop).Hash
            # A file that is not the one that was put there is never offered.
            if ($hash -ine [string]$about.sha256) { Write-NebulaLog ('Moteur ignoré, empreinte différente : ' + $dir.Name); continue }
            [pscustomobject]@{ Id=$dir.Name; Name=[string]$about.name; Version=[string]$about.version; Note=[string]$about.note; Env=@($about.env); Folder=$dir.FullName; Private=([bool]$about.private); Hash=$hash; Active=($hash -eq $live) }
        } catch { Write-NebulaLog ('Moteur illisible : ' + $dir.Name + ' : ' + $_.Exception.Message) }
    }
    return @($found | Sort-Object Name)
}

function Set-ActiveEngine([string]$Id) {
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant de changer de moteur.' 'Moteur' 'Warning'; return $false }
    $choices = @(Get-EngineChoices); $pick = $choices | Where-Object Id -EQ $Id | Select-Object -First 1
    if ($null -eq $pick) { Message 'Ce moteur est introuvable ou son fichier a changé.' 'Moteur' 'Error'; return $false }
    if ($pick.Active) { return $true }
    # The engine in use must have its own copy, or it would be lost.
    if (@($choices | Where-Object Active).Count -eq 0) { Message 'Le moteur actuel n''a pas de copie dans le dossier « engines ». Rien n''a été changé.' 'Moteur' 'Error'; return $false }
    $next = $script:CorePath + '.next'
    try {
        Copy-Item -LiteralPath (Join-Path $pick.Folder 'vodka.exe') -Destination $next -Force -ErrorAction Stop
        if ((Get-FileHash -LiteralPath $next -Algorithm SHA256 -ErrorAction Stop).Hash -ne $pick.Hash) { throw 'copie incomplète' }
        $shaders = Join-Path $pick.Folder 'shader-replace'; $target = Join-Path $script:CoreRoot 'shader-replace'
        # An engine with private folders reads its shaders where they are: they never mix with another engine's.
        if (-not $pick.Private -and (Test-Path -LiteralPath $shaders -PathType Container)) { foreach ($f in Get-ChildItem -LiteralPath $shaders) { Copy-Item -LiteralPath $f.FullName -Destination $target -Recurse -Force -ErrorAction Stop } }
        Move-Item -LiteralPath $next -Destination $script:CorePath -Force -ErrorAction Stop
        $before = ConvertTo-UiCase ($script:EngineName + ' ' + $script:VodkaVersion)
        $script:VodkaVersion = Get-VodkaVersion
        if ($null -ne $script:Window) {
            $foot = $script:Window.FindName('FooterFacts')
            if ($null -ne $foot -and $foot.Text.StartsWith($before)) { $foot.Text = (ConvertTo-UiCase ($script:EngineName + ' ' + $script:VodkaVersion)) + $foot.Text.Substring($before.Length) }
            Update-LauncherState
        }
        Write-NebulaLog ('Moteur choisi : ' + $pick.Name + ' ' + $pick.Version)
        return $true
    } catch {
        Remove-Item -LiteralPath $next -Force -ErrorAction SilentlyContinue
        Message ('Le moteur n''a pas été changé : ' + $_.Exception.Message) 'Moteur' 'Error'; return $false
    }
}

# Nebula's protections for an engine built by others: switches that engine documents, listed in its engine.json as
# "env" and sent at launch only. An entry can be limited to RTX series ("rtx": [20,30,40]).
function Get-EngineProtections([string]$GpuName) {
    $out = [ordered]@{}
    $active = @(Get-EngineChoices | Where-Object Active)[0]
    if ($null -eq $active) { return $out }
    $series = $(if ($GpuName -match '(?i)\bRTX\s*(20|30|40|50)\d\d') { [int]$Matches[1] } else { 0 })
    foreach ($entry in @($active.Env)) {
        if ($null -eq $entry -or [string]$entry.name -notmatch '^LARP_[A-Z0-9_]+$') { continue }
        if ($null -ne $entry.rtx -and @($entry.rtx) -notcontains $series) { continue }
        $out[[string]$entry.name] = [string]$entry.value
    }
    return $out
}

# Where the engine in use reads its replacement shaders and keeps its shader cache. An engine of another family
# ("private" in its engine.json) has its own folders: the caches of the others are never touched by it.
function Get-EngineFolders {
    $shaders = Join-Path $script:CoreRoot 'shader-replace'; $cache = [string]$script:Config.paths.cacheDir
    $active = @(Get-EngineChoices | Where-Object Active)[0]
    if ($null -ne $active -and $active.Private) {
        $shaders = Join-Path $active.Folder 'shader-replace'
        if (-not [string]::IsNullOrWhiteSpace($cache)) { $cache = $cache.TrimEnd('\') + '-' + $active.Id }
    }
    return [pscustomobject]@{ Shaders=$shaders; Cache=$cache }
}

# The NVIDIA driver keeps only 512 MB for a game's shaders unless this program's profile says more. When a driver
# update wipes that profile, the card can drop out after a while (0x887A0005). The engine says at each start whether
# the setting is there; a repair made since is noted by Nebula, for the driver it was made with.
function Get-ShaderHeapState {
    if (-not $script:HardwareProfile.IsNvidiaRtx) { return 'none' }
    $log = Get-ChildItem -LiteralPath $script:LogPath -Filter 'vodka-*.stderr.log' -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 0 } | Sort-Object Name -Descending | Select-Object -First 5
    $state = 'unknown'; $when = [DateTime]::MinValue
    foreach ($file in @($log)) {
        try {
            $fs = [IO.FileStream]::new($file.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
            try { $buffer = New-Object byte[] 131072; $n = $fs.Read($buffer,0,$buffer.Length); $text = [Text.Encoding]::UTF8.GetString($buffer,0,$n) } finally { $fs.Dispose() }
        } catch { continue }
        $line = [regex]::Match($text,'NVIDIA driver profile: [^\r\n]*')
        if (-not $line.Success) { continue }
        $when = $file.CreationTime
        $state = $(if ($line.Value -match 'not set|could not be written') { 'missing' } elseif ($line.Value -match 'set|written') { 'set' } else { 'unknown' })
        break
    }
    $note = Join-Path (Split-Path -Parent $script:LogPath) 'nvidia-shader-heap.json'
    if ($state -eq 'missing' -and (Test-Path -LiteralPath $note -PathType Leaf)) {
        try {
            $done = Get-Content -LiteralPath $note -Raw -Encoding UTF8 | ConvertFrom-Json
            if ([DateTime]$done.when -gt $when -and [string]$done.driver -eq [string]$script:HardwareProfile.DriverVersion) { $state = 'repaired' }
        } catch { }
    }
    return $state
}

# Runs the engine's own « nvprofile » command as administrator (Windows asks). It writes one setting of the NVIDIA
# profile of vodka.exe and starts no game. LARP_CACHE_DIR keeps the driver's own shader cache where it is.
function Repair-ShaderHeap {
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant cette réparation.' 'Réglage NVIDIA' 'Warning'; return $false }
    if (@(Get-EngineChoices | Where-Object Active).Count -ne 1) { Message 'Le moteur en place n''est pas reconnu : réparation annulée.' 'Réglage NVIDIA' 'Error'; return $false }
    $cache = (Get-EngineFolders).Cache
    if ($cache -match '["%&|<>^]' -or $script:CorePath -match '["%&|<>^]') { Message 'Le chemin du moteur contient un caractère que Windows ne peut pas transmettre.' 'Réglage NVIDIA' 'Error'; return $false }
    try {
        $run = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\cmd.exe') -ArgumentList ('/d /c "set "LARP_CACHE_DIR=' + $cache + '"&& "' + $script:CorePath + '" nvprofile"') -Verb RunAs -WindowStyle Hidden -PassThru -ErrorAction Stop
        if (-not $run.WaitForExit(60000)) { throw 'la commande n''a pas répondu en une minute' }
        if ($run.ExitCode -ne 0) { throw ('code ' + $run.ExitCode) }
        $note = Join-Path (Split-Path -Parent $script:LogPath) 'nvidia-shader-heap.json'
        [IO.File]::WriteAllText($note,([pscustomobject]@{ when=(Get-Date).ToString('o'); driver=[string]$script:HardwareProfile.DriverVersion } | ConvertTo-Json),$script:Utf8NoBom)
        Write-NebulaLog 'Réglage NVIDIA de la mémoire des shaders remis pour vodka.exe.'
        return $true
    } catch {
        Write-NebulaLog ('Réglage NVIDIA non remis : ' + $_.Exception.Message)
        Message ('Le réglage n''a pas été remis : ' + $_.Exception.Message) 'Réglage NVIDIA' 'Warning'; return $false
    }
}

function New-EnginePicker {
    # Nebula Engine Beta is the one engine offered; another one shows only while it is still in use.
    $choices = @(Get-EngineChoices | Where-Object { $_.Name -eq $script:MainEngineName -or $_.Active }); if ($choices.Count -lt 2) { return $null }
    $grid = New-Object System.Windows.Controls.Primitives.UniformGrid; $grid.Columns = [Math]::Min(3,$choices.Count); $grid.Margin = [System.Windows.Thickness]::new(0,20,0,0)
    foreach ($c in $choices) {
        $card = New-Object System.Windows.Controls.Border; $card.CornerRadius = [System.Windows.CornerRadius]::new(16); $card.Padding = [System.Windows.Thickness]::new(20,16,20,14); $card.Margin = [System.Windows.Thickness]::new(0,0,14,0)
        $card.Background = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(150,24,22,40)); $card.BorderThickness = [System.Windows.Thickness]::new(1)
        $card.BorderBrush = [System.Windows.Media.SolidColorBrush]::new($(if ($c.Active) { [System.Windows.Media.Color]::FromArgb(220,168,121,255) } else { [System.Windows.Media.Color]::FromArgb(40,255,255,255) }))
        $body = New-Object System.Windows.Controls.StackPanel
        [void]$body.Children.Add((Txt-Display ($c.Name + ' ' + $c.Version) 22))
        $note = Txt $c.Note 12.5 '#A0ADBF'; $note.TextWrapping = 'Wrap'; $note.Margin = [System.Windows.Thickness]::new(0,4,0,6); [void]$body.Children.Add($note)
        if ($c.Active) { $on = Txt 'Utilisé en ce moment' 13 '#C4B0FF' 'SemiBold'; $on.Margin = [System.Windows.Thickness]::new(0,14,0,8); [void]$body.Children.Add($on) }
        else {
            $engineId = [string]$c.Id
            $use = Button 'Utiliser ce moteur' ({ if (Set-ActiveEngine $engineId) { Set-Page 'engines' } }.GetNewClosure())
            [void]$body.Children.Add($use)
        }
        $card.Child = $body; [void]$grid.Children.Add($card)
    }
    return $grid
}

function Get-VodkaVersion {
    $script:EngineName = 'Nebula Engine'
    if (-not (Test-EnginePresent)) { $script:EngineName = 'Moteur'; return 'absent' }
    $active = @(Get-EngineChoices | Where-Object Active)[0]
    if ($null -ne $active) { $script:EngineName = $active.Name; return $active.Version }
    $changelog=Join-Path $script:CoreRoot 'CHANGELOG.md'
    if(Test-Path -LiteralPath $changelog){$first=Get-Content -LiteralPath $changelog -TotalCount 8 | Where-Object {$_ -match '^##\s+\d+\.\d+\.\d+'} | Select-Object -First 1;if($first -match '^##\s+(\d+\.\d+\.\d+)') {return $Matches[1]}}
    return 'inconnue'
}

function Get-HardwareProfile {
    $gpuName = 'Carte graphique non détectée'
    $cpuName = 'Processeur non détecté'
    $driverVersion = ''
    $vramGb = 0
    $ramGb = 0
    $cpuCores = 6
    $logicalProcessors = 12
    $displayWidth = 1920
    $displayHeight = 1080
    $gpuRows = @()
    try { $gpuRows = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -and $_.Name -notmatch 'Microsoft Basic' }) } catch { }
    if ($gpuRows.Count -eq 0) { try { $gpuRows = @(Get-WmiObject -Class Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -and $_.Name -notmatch 'Microsoft Basic' }) } catch { } }
    $gpuRow = $gpuRows | Where-Object { $_.Name -match '(?i)NVIDIA|RTX' } | Select-Object -First 1
    if (-not $gpuRow) { $gpuRow = $gpuRows | Where-Object { $_.Name -match '(?i)AMD|Radeon|Arc' } | Select-Object -First 1 }
    if (-not $gpuRow) { $gpuRow = $gpuRows | Select-Object -First 1 }
    if ($gpuRow) { $gpuName = [string]$gpuRow.Name; $driverVersion = [string]$gpuRow.DriverVersion }
    try {
        $cpuRow = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        if ($cpuRow) { $cpuName = [string]$cpuRow.Name; if ($cpuRow.NumberOfCores -gt 0) { $cpuCores = [int]$cpuRow.NumberOfCores }; if ($cpuRow.NumberOfLogicalProcessors -gt 0) { $logicalProcessors = [int]$cpuRow.NumberOfLogicalProcessors } }
    } catch { try { $cpuRow = Get-WmiObject -Class Win32_Processor -ErrorAction Stop | Select-Object -First 1; if ($cpuRow) { $cpuName = [string]$cpuRow.Name; if ($cpuRow.NumberOfCores -gt 0) { $cpuCores = [int]$cpuRow.NumberOfCores }; if ($cpuRow.NumberOfLogicalProcessors -gt 0) { $logicalProcessors = [int]$cpuRow.NumberOfLogicalProcessors } } } catch { } }
    try { $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop; $ramGb = [int][Math]::Round(([double]$computer.TotalPhysicalMemory / 1GB)) } catch { }
    try { $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $displayWidth = [int]$bounds.Width; $displayHeight = [int]$bounds.Height } catch { }
    $smiPaths = @()
    try { $smiPaths += (Get-Command 'nvidia-smi.exe' -ErrorAction Stop).Source } catch { }
    $smiPaths += @((Join-Path $env:ProgramFiles 'NVIDIA Corporation\NVSMI\nvidia-smi.exe'),(Join-Path $env:WINDIR 'System32\nvidia-smi.exe'))
    foreach ($smiPath in $smiPaths | Select-Object -Unique) {
        if (-not (Test-Path -LiteralPath $smiPath)) { continue }
        try {
            $smiRow = & $smiPath --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>$null | Select-Object -First 1
            if ($smiRow -match '^\s*(.+?),\s*(\d+)\s*MiB,\s*(.+?)\s*$') { $gpuName = $Matches[1].Trim(); $vramGb = [int][Math]::Round(([double]$Matches[2] / 1024)); $driverVersion = $Matches[3].Trim(); break }
        } catch { }
    }
    if ($vramGb -eq 0 -and $gpuRow) {
        # Display driver registry values retain the full memory size on cards where WMI truncates AdapterRAM.
        $displayClass = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        $pnpId = [string]$gpuRow.PNPDeviceID
        try {
            foreach ($adapterKey in Get-ChildItem -LiteralPath $displayClass -ErrorAction Stop | Where-Object { $_.PSChildName -match '^\d{4}$' }) {
                $adapterInfo = Get-ItemProperty -LiteralPath $adapterKey.PSPath -ErrorAction SilentlyContinue
                if (-not $adapterInfo) { continue }
                $matchingId = [string]$adapterInfo.MatchingDeviceId
                $driverDesc = [string]$adapterInfo.DriverDesc
                $sameAdapter = ($matchingId -and $pnpId.StartsWith($matchingId,[StringComparison]::OrdinalIgnoreCase)) -or ($driverDesc -and $driverDesc -eq $gpuName)
                if (-not $sameAdapter) { continue }
                $registryBytes = $adapterInfo.'HardwareInformation.qwMemorySize'
                if ($registryBytes -is [byte[]] -and $registryBytes.Length -ge 8) { $registryBytes = [BitConverter]::ToUInt64($registryBytes,0) }
                if (-not $registryBytes) { $registryBytes = $adapterInfo.'HardwareInformation.MemorySize' }
                $registryBytes = [long]$registryBytes
                if ($registryBytes -ge 1GB -and $registryBytes -le 128GB) { $vramGb = [int][Math]::Round($registryBytes / 1GB); break }
            }
        } catch { }
    }
    if ($vramGb -eq 0 -and $gpuRow) {
        # AdapterRAM is 32-bit on this WMI class and can truncate cards with 4+ GiB.
        $adapterBytes = 0L
        try { $adapterBytes = [long]$gpuRow.AdapterRAM } catch { }
        if ($adapterBytes -gt 0 -and $adapterBytes -lt 4GB) { $vramGb = [int][Math]::Round($adapterBytes / 1GB) }
    }
    if ($vramGb -eq 0) {
        $vramModels = @(
            @{ Pattern='(?i)RTX\s*5090'; Gb=32 }, @{ Pattern='(?i)RTX\s*5080'; Gb=16 }, @{ Pattern='(?i)RTX\s*5070\s*Ti'; Gb=16 }, @{ Pattern='(?i)RTX\s*5070'; Gb=12 },
            @{ Pattern='(?i)RTX\s*5060\s*Ti.*16\s*GB'; Gb=16 }, @{ Pattern='(?i)RTX\s*5060\s*Ti'; Gb=8 }, @{ Pattern='(?i)RTX\s*(5060|5050)'; Gb=8 },
            @{ Pattern='(?i)RTX\s*4090'; Gb=24 }, @{ Pattern='(?i)RTX\s*(4080\s*Super|4080)'; Gb=16 }, @{ Pattern='(?i)RTX\s*4070\s*Ti\s*Super'; Gb=16 }, @{ Pattern='(?i)RTX\s*(4070\s*Ti|4070\s*Super|4070)'; Gb=12 }, @{ Pattern='(?i)RTX\s*4060\s*Ti.*16\s*GB'; Gb=16 }, @{ Pattern='(?i)RTX\s*4060\s*Ti'; Gb=8 }, @{ Pattern='(?i)RTX\s*4060'; Gb=8 },
            @{ Pattern='(?i)RTX\s*3090'; Gb=24 }, @{ Pattern='(?i)RTX\s*3080\s*Ti'; Gb=12 }, @{ Pattern='(?i)RTX\s*3080\s*12\s*GB'; Gb=12 }, @{ Pattern='(?i)RTX\s*3080'; Gb=10 }, @{ Pattern='(?i)RTX\s*(3070\s*Ti|3070|3060\s*Ti)'; Gb=8 }, @{ Pattern='(?i)RTX\s*3060.*8\s*GB'; Gb=8 }, @{ Pattern='(?i)RTX\s*3060'; Gb=12 }, @{ Pattern='(?i)RTX\s*3050'; Gb=8 },
            @{ Pattern='(?i)RX\s*9070\s*XT'; Gb=16 }, @{ Pattern='(?i)RX\s*9070'; Gb=16 }, @{ Pattern='(?i)RX\s*9060\s*XT.*8\s*GB'; Gb=8 }, @{ Pattern='(?i)RX\s*9060\s*XT'; Gb=16 },
            @{ Pattern='(?i)RX\s*7900\s*XTX'; Gb=24 }, @{ Pattern='(?i)RX\s*7900\s*XT'; Gb=20 }, @{ Pattern='(?i)RX\s*(7900\s*GRE|7800\s*XT|7600\s*XT)'; Gb=16 }, @{ Pattern='(?i)RX\s*7700\s*XT'; Gb=12 }, @{ Pattern='(?i)RX\s*7600'; Gb=8 },
            @{ Pattern='(?i)RX\s*(6750\s*XT|6700\s*XT)'; Gb=12 }, @{ Pattern='(?i)RX\s*6700'; Gb=10 }, @{ Pattern='(?i)RX\s*(6650\s*XT|6600\s*XT|6600)'; Gb=8 }, @{ Pattern='(?i)RX\s*(6500\s*XT|6400)'; Gb=4 },
            @{ Pattern='(?i)ARC\s*B580'; Gb=12 }, @{ Pattern='(?i)ARC\s*B570'; Gb=10 }, @{ Pattern='(?i)ARC\s*A770'; Gb=16 }, @{ Pattern='(?i)ARC\s*(A750|A580)'; Gb=8 }, @{ Pattern='(?i)ARC\s*A380'; Gb=6 }
        )
        foreach ($model in $vramModels) { if ($gpuName -match $model.Pattern) { $vramGb = [int]$model.Gb; break } }
    }
    $isRtx50 = $gpuName -match '(?i)RTX\s*50\d{2}'
    $isRtx40 = $gpuName -match '(?i)RTX\s*40\d{2}'
    $isRtx30 = $gpuName -match '(?i)RTX\s*30\d{2}'
    $isRtx20 = $gpuName -match '(?i)RTX\s*20\d{2}'
    $isNvidiaRtx = $gpuName -match '(?i)RTX\s*\d{4}'
    $isIntelArc = $gpuName -match '(?i)(Intel.*Arc|\bArc\s*[AB]\d{3}\b)'
    $isRadeon = $gpuName -match '(?i)AMD|Radeon'
    $isRadeonRdna2Plus = [bool]($isRadeon -and $gpuName -match '(?i)RX\s*(6|7|9)\d{3}')
    $vodkaVersionParsed = [version]'0.0.0'
    $vodkaSupportsRadeon = [bool]([version]::TryParse([string]$script:VodkaVersion,[ref]$vodkaVersionParsed) -and $vodkaVersionParsed -ge [version]'0.7.0')
    $target3070Profile = [bool]($gpuName -match '(?i)RTX\s*3070(?:\D|$)' -and $vramGb -eq 8 -and $ramGb -ge 32 -and $cpuName -match '(?i)Ryzen\s+7\s+5800X')
    $hasMfgUnlocker = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll')
    $nativeMfg = [bool]$isRtx50
    $mfgUnlockerAvailable = [bool]($hasMfgUnlocker -and ($isRtx20 -or $isRtx30 -or $isRtx40))
    $useMfgUnlocker = $mfgUnlockerAvailable
    # Keep third-party MFG opt-in on RTX 30 generally; enable 2x only for the verified 3070 target profile.
    if ($isRtx30) { $useMfgUnlocker = [bool]($target3070Profile -and $mfgUnlockerAvailable) }
    # Same rule on RTX 20: an unofficial frame generator is never on unless the player asks for it.
    if ($isRtx20) { $useMfgUnlocker = $false }
    $hasStreamline = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'streamline')
    $hasFsr = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'fsr')
    $hasXeSsfG = (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'xess\libxess_fg.dll')) -and (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'xess\libxell.dll'))
    $hasXeSS = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'xess\libxess.dll')
    if ($nativeMfg -and $hasStreamline) { $frameGeneration = '2x' }
    elseif ($hasStreamline -and $isRtx40) { $frameGeneration = '2x' }
    elseif ($hasStreamline -and $useMfgUnlocker) { $frameGeneration = '2x' }
    else { $frameGeneration = 'off' }
    if ($vramGb -ge 16 -and $displayWidth -ge 3840 -and $displayHeight -ge 2160) { $resolution = '3840x2160' }
    elseif ($vramGb -ge 8 -and $displayWidth -ge 2560 -and $displayHeight -ge 1440) { $resolution = '2560x1440' }
    else { $resolution = '1920x1080' }
    $upscalerMode = if ($resolution -eq '3840x2160') { 'performance' } else { 'quality' }
    # RTX 20 and 30 in 1440p: Quality draws 1707x960, too much for these cards with ray tracing. The entry cards
    # (2050 to 2070, 3050, 3060) draw 1280x720 and the others 1485x835; DLSS still outputs 1440p. 1080p keeps Quality.
    if (($isRtx20 -or $isRtx30) -and $resolution -eq '2560x1440' -and -not $target3070Profile) {
        $entryCard = $gpuName -match '(?i)RTX\s*(2050|2060|2070(?!\s*Super)|3050|3060(?!\s*Ti))'
        if ($entryCard) { $upscalerMode = 'performance' } elseif ($vramGb -le 12) { $upscalerMode = 'balanced' }
    }
    $threads = [int]$logicalProcessors; if ($threads -le 0) { $threads = [Environment]::ProcessorCount }
    if ($threads -ge 16) { $workers = 8 } elseif ($threads -ge 14) { $workers = 7 } else { $workers = 6 }
    $textureDetail = if ($vramGb -eq 0 -or $vramGb -le 8) { '1 level down' } else { 'default' }
    $hasDlss = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss')
    if ($isNvidiaRtx -and $hasDlss) { $preferredUpscaler = 'dlss' }
    elseif ($isIntelArc -and $hasXeSS) { $preferredUpscaler = 'xess' }
    elseif ($isRadeon -and $hasFsr) { $preferredUpscaler = 'fsr' }
    elseif ($hasFsr) { $preferredUpscaler = 'fsr' }
    elseif ($hasXeSS) { $preferredUpscaler = 'xess' }
    else { $preferredUpscaler = 'default' }
    $vramLabel = if ($vramGb -gt 0) { "$vramGb GB" } else { 'VRAM inconnue' }
    $ramLabel = if ($ramGb -gt 0) { "$ramGb GB RAM" } else { 'RAM inconnue' }
    $summary = "$gpuName / $vramLabel • $cpuName • $ramLabel • Frame Generation $frameGeneration"
    if ($nativeMfg -and $hasStreamline) { $featureNote = 'RTX 50 : DLSS natif; 2× conseillé par défaut. Les multiplicateurs supérieurs augmentent les images générées, pas le rythme de rendu réel.' }
    elseif ($isRtx30 -and $useMfgUnlocker -and $hasStreamline) { $featureNote = 'RTX 30 : DLSS SR; Frame Generation 2× via Unlocker uniquement avec XeMFG vérifié. Le modèle K reste le choix léger; le profil RTX 3070 vise 60 FPS natifs et FG 2×, soit 120 affichés au mieux si 60 natifs sont tenus, pas 120 FPS calculés.' }
    elseif ($isRtx30) { $featureNote = 'RTX 30 : DLSS SR; M/L peuvent coûter davantage sans FP8. Le modèle K offre un bon équilibre; FG tierce reste désactivée par défaut.' }
    elseif ($isRtx20) { $featureNote = 'RTX 20 : DLSS modèle K, le plus léger pour cette carte. La Frame Generation tierce reste désactivée par défaut; tu peux l''activer toi-même.' }
    elseif ($isRtx40 -and $useMfgUnlocker -and $hasStreamline) { $featureNote = 'RTX 40 : DLSS SR et FG 2×; les options Unlocker sont limitées aux runtimes vérifiés.' }
    elseif ($isRtx40 -and $hasStreamline) { $featureNote = 'RTX 40 : DLSS SR et FG 2×. Auto laisse Nebula Engine et le pilote choisir selon le mode de rendu.' }
    elseif ($isNvidiaRtx -and ($hasFsr -or $hasXeSsfG)) { $featureNote = 'RTX : FSR/XeSS Frame Generation 2× est disponible en option avec les runtimes; le profil laisse cette génération désactivée par défaut.' }
    elseif ($isIntelArc -and $hasXeSS) { $featureNote = 'Intel Arc : XeSS est choisi comme upscaler si son runtime est installé; FSR reste disponible en secours. La génération XeSS se règle séparément.' }
    elseif ($isIntelArc) { $featureNote = 'Intel Arc : sans runtime XeSS, le profil choisit FSR si disponible, sinon le rendu du jeu.' }
    elseif ($isRadeonRdna2Plus -and $vodkaSupportsRadeon) { $featureNote = 'Radeon RDNA 2+ avec Nebula Engine Beta : prise en charge expérimentale. FSR est le profil par défaut; FG FSR/XeSS 2× reste optionnelle et dépend des runtimes.' }
    elseif ($isRadeon) { $featureNote = 'Support Radeon expérimental dans Nebula Engine Beta pour RX 6000/7000/9000; cette carte ou cette version n''est pas confirmée. Utilise FSR/Auto et garde la Frame Generation désactivée.' }
    elseif (($isRtx50 -or $isRtx40 -or $isRtx30) -and -not $hasStreamline) { $featureNote = 'Streamline manque : Frame Generation désactivée; DLSS Super Resolution reste disponible si son runtime est installé.' }
    else { $featureNote = 'Profil prudent basé sur le matériel détecté; les fonctions non confirmées restent désactivées.' }
    $preferredFrameGenerator = if ($isRadeon -and $hasFsr) { 'fsr' } elseif ($isNvidiaRtx -and $hasStreamline) { 'dlss' } elseif ($isRadeon -and $hasXeSsfG) { 'xess' } elseif ($hasFsr) { 'fsr' } else { 'dlss' }
    $radeonFrameGeneration = [bool]($isRadeonRdna2Plus -and $vodkaSupportsRadeon -and ($hasFsr -or $hasXeSsfG))
    return [pscustomobject]@{
        GpuName=$gpuName; VramGb=$vramGb; DriverVersion=$driverVersion; CpuName=$cpuName; CpuCores=$cpuCores; LogicalProcessors=$logicalProcessors; DisplayWidth=$displayWidth; DisplayHeight=$displayHeight; CompileJobs=[int][Math]::Max(2,[Math]::Min(24,[Math]::Round($logicalProcessors * 0.75))); RamGb=$ramGb
        Resolution=$resolution; FrameGeneration=$frameGeneration; FrameRate='60'; UpscalerMode=$upscalerMode; TextureDetail=$textureDetail
        Workers=$workers; RayTracing='hardware'; NativeMfg=$nativeMfg; IsNvidiaRtx=$isNvidiaRtx; IsIntelArc=$isIntelArc; IsRadeon=$isRadeon; IsRadeonRdna2Plus=$isRadeonRdna2Plus; SupportsRadeonCore=$vodkaSupportsRadeon; IsRtx20=$isRtx20; IsRtx30=$isRtx30; IsRtx40=$isRtx40; IsRtx50=$isRtx50; IsTarget3070Profile=$target3070Profile; HasDlss=$hasDlss; HasStreamline=$hasStreamline; HasFsr=$hasFsr; HasXeSS=$hasXeSS; HasXeSsfG=$hasXeSsfG; MfgUnlockerAvailable=$mfgUnlockerAvailable; SupportsFrameGeneration=[bool](($hasStreamline -and ($nativeMfg -or $isRtx40 -or $mfgUnlockerAvailable)) -or $radeonFrameGeneration -or $hasFsr); PreferredUpscaler=$preferredUpscaler; PreferredFrameGenerator=$preferredFrameGenerator; DlssPreset=$(if($isRtx20 -or $isRtx30){'K'}else{'default'})
        MaxFrameGeneration=$(if($hasStreamline -and $nativeMfg){'4x'}elseif($hasStreamline -and $mfgUnlockerAvailable){'4x'}elseif($hasStreamline -and $isRtx40){'2x'}elseif($radeonFrameGeneration -or $hasFsr){'2x'}else{'off'}); UseMfgUnlocker=$useMfgUnlocker; Summary=$summary; FeatureNote=$featureNote
    }
}

# the engine reads every `key = value` line whatever its section, and the last line of a key wins
# (crates/larp-hle/src/settings/file.rs). Read it the same way so Nebula shows what the game uses.
function Get-IniEntry([string]$Line) {
    $t = $Line.Trim()
    if ($t.Length -eq 0 -or $t.StartsWith(';') -or $t.StartsWith('#') -or $t.StartsWith('[')) { return $null }
    $equals = $t.IndexOf('=')
    if ($equals -lt 1) { return $null }
    $value = $t.Substring($equals + 1)
    $cut = $value.IndexOfAny([char[]]@(';','#'))
    if ($cut -ge 0) { $value = $value.Substring(0,$cut) }
    return @($t.Substring(0,$equals).Trim().ToLowerInvariant(), $value.Trim())
}

function Read-Ini([string]$Path) {
    $map = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $map }
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        $entry = Get-IniEntry $line
        if ($null -ne $entry) { $map[$entry[0]] = $entry[1] }
    }
    return $map
}

# Writes the given keys the way the engine's own menu does: the key's last line is replaced; a missing key
# goes at the end of its section ([picture] or [untested]). Keys the engine 0.7.6 does not know, written by
# older versions, are turned into comments so the game log stops reporting them. Comments stay.
function Write-PictureIni([hashtable]$Values) {
    foreach ($key in @($Values.Keys)) {
        if (-not (Test-VodkaValue $key ([string]$Values[$key]))) { throw "Valeur refusée par Nebula Engine : $key = $($Values[$key]). Rien n'a été écrit." }
    }
    $lines = New-Object 'System.Collections.Generic.List[string]'
    if (Test-Path -LiteralPath $script:SettingsPath) { foreach ($line in [System.IO.File]::ReadAllLines($script:SettingsPath)) { [void]$lines.Add($line) } }
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $entry = Get-IniEntry $lines[$i]
        if ($null -ne $entry -and $script:VodkaObsoleteKeys -contains $entry[0]) { $lines[$i] = '; [Nebula] ignoré par Nebula Engine : ' + $lines[$i].Trim() }
    }
    foreach ($key in @($Values.Keys)) {
        $text = ('{0} = {1}' -f $key,[string]$Values[$key])
        $last = -1
        for ($i = 0; $i -lt $lines.Count; $i++) { $entry = Get-IniEntry $lines[$i]; if ($null -ne $entry -and $entry[0] -eq $key) { $last = $i } }
        if ($last -ge 0) { $lines[$last] = $text; continue }
        $section = if ($script:VodkaUntestedKeys.Contains($key)) { 'untested' } else { 'picture' }
        $start = -1
        for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -ieq "[$section]") { $start = $i; break } }
        if ($start -lt 0) {
            if ($lines.Count -gt 0) { [void]$lines.Add('') }
            [void]$lines.Add("[$section]"); [void]$lines.Add($text); continue
        }
        $end = $lines.Count
        for ($i = $start + 1; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim().StartsWith('[')) { $end = $i; break } }
        $after = $start
        for ($i = $end - 1; $i -gt $start; $i--) { if ($null -ne (Get-IniEntry $lines[$i])) { $after = $i; break } }
        $lines.Insert($after + 1, $text)
    }
    $parent = Split-Path -Parent $script:SettingsPath
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    $temp = $script:SettingsPath + '.nebula-new'
    [System.IO.File]::WriteAllText($temp,(($lines.ToArray()) -join [Environment]::NewLine) + [Environment]::NewLine,$script:Utf8NoBom)
    if (Test-Path -LiteralPath $script:SettingsPath) { [System.IO.File]::Replace($temp,$script:SettingsPath,[NullString]::Value) } else { [System.IO.File]::Move($temp,$script:SettingsPath) }
}

function Save-Json([string]$Path,$Object) {
    [System.IO.File]::WriteAllText($Path,($Object | ConvertTo-Json -Depth 60),$script:Utf8NoBom)
}

# The NVIDIA driver as 610.88, from nvidia-smi or from Windows' 32.0.16.1088 form (last five digits).
function Get-NvidiaDriverNumber([string]$Driver) {
    if ($Driver -match '^\d{3}\.\d{2}$') { return [double]::Parse($Driver,[Globalization.CultureInfo]::InvariantCulture) }
    $digits = ($Driver -replace '[^0-9]','')
    if ($digits.Length -ge 5) { $tail = $digits.Substring($digits.Length - 5); return [double]($tail.Substring(0,3) + '.' + $tail.Substring(3)) / 1 }
    return 0.0
}

$script:VodkaRuntimePackages = @{
    'dlss-nr-compat' = @{ Title='DLSS 5 Neural Rendering 310.9.16 (RTX 20/30/40, openNR)'; Folder='dlss-nr-compat'; Url='https://github.com/ShyVortex/dlss-unlocked/releases/download/NR-v0.10.11/dlss-unlocked-standalone-NR-v0.10.11.zip'; ArchiveSha='ccdaeed76f8a1cf4247909b11635b79aa23a727012a7baf867c8b4796f7488e4'; File='nvngx_dlssnr.dll'; Sha='cdfa6c1ec784867182164c7836f324f087b5c9f374d0c9fe46f54999feabf3ed'; SizeMb=711 }
    'dlss-nr' = @{ Title='DLSS 5 Neural Rendering 310.9.16 (RTX 50, signé NVIDIA)'; Folder='dlss'; Url='https://github.com/ShyVortex/dlss-unlocked/releases/download/NR-v0.10.11/dlss-unlocked-standalone-NR-v0.10.11.zip'; ArchiveSha='ccdaeed76f8a1cf4247909b11635b79aa23a727012a7baf867c8b4796f7488e4'; File='nvngx_dlssnr.dll'; Sha='2bc19bc09a7b89dd44f73e2ac0108fcc586e2154bdd0830f242f4f040e28789f'; SizeMb=711 }
}

# Downloads one package in the background (the window stays usable) and reopens the page when done.
function Install-VodkaRuntime([string]$Id,[string]$ReturnPage='graphics',[switch]$NoPrompt,[scriptblock]$Then) {
    $pkg = $script:VodkaRuntimePackages[$Id]
    if ($null -eq $pkg) { return }
    if ($null -ne $script:RuntimeJob) { Message 'Un téléchargement est déjà en cours.' 'Runtimes' 'Information'; return }
    $answer = if ($NoPrompt) { [System.Windows.MessageBoxResult]::Yes } else { [System.Windows.MessageBox]::Show($script:Window,("Télécharger " + $pkg.Title + " (~" + $pkg.SizeMb + " Mo) depuis la source utilisée par Nebula Engine ?" + [Environment]::NewLine + "Nebula vérifie l'empreinte SHA-256 fixée par Nebula Engine et n'écrit que dans " + $pkg.Folder + "\ ; aucun fichier existant n'est remplacé."),'Runtimes Nebula Engine',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Question) }
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }
    $worker = {
        param($Url,$ArchiveSha,$File,$Sha,$TargetDir)
        $ErrorActionPreference = 'Stop'
        $target = Join-Path $TargetDir $File
        if (Test-Path -LiteralPath $target) { return "déjà présent : $target" }
        $work = Join-Path ([IO.Path]::GetTempPath()) ('nebula-runtime-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $work -Force | Out-Null
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $download = Join-Path $work 'download.bin'
            $web = New-Object System.Net.WebClient; $web.Headers['User-Agent'] = 'NebulaLauncher'; $web.DownloadFile($Url,$download)
            $hashOf = { param($p) (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() }
            $candidate = $download
            if ($ArchiveSha) {
                if ((& $hashOf $download) -ne $ArchiveSha) { throw 'empreinte de l''archive différente de celle fixée par Nebula Engine' }
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $zip = [System.IO.Compression.ZipFile]::OpenRead($download); $candidate = $null
                try {
                    foreach ($entry in $zip.Entries) {
                        if ($entry.Name -ne $File) { continue }
                        $out = Join-Path $work ([Guid]::NewGuid().ToString('N'))
                        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$out,$false)
                        if ((& $hashOf $out) -eq $Sha) { $candidate = $out; break }
                        Remove-Item -LiteralPath $out -Force
                    }
                } finally { $zip.Dispose() }
                if ($null -eq $candidate) { throw "aucun $File de l'archive n'a l'empreinte fixée par Nebula Engine" }
            } elseif ((& $hashOf $download) -ne $Sha) { throw 'empreinte du fichier différente de celle fixée par Nebula Engine' }
            New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
            Move-Item -LiteralPath $candidate -Destination $target
            return "installé : $target (SHA-256 $Sha)"
        } finally { try { Remove-Item -LiteralPath $work -Recurse -Force } catch { } }
    }
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript($worker).AddArgument($pkg.Url).AddArgument($pkg.ArchiveSha).AddArgument($pkg.File).AddArgument($pkg.Sha).AddArgument((Join-Path $script:CoreRoot $pkg.Folder))
    $script:RuntimeJob = [pscustomobject]@{ Shell=$ps; Handle=$ps.BeginInvoke(); Title=$pkg.Title; Page=$ReturnPage; Then=$Then }
    $script:RuntimeTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:RuntimeTimer.Interval = [TimeSpan]::FromSeconds(2)
    $script:RuntimeTimer.Add_Tick({
        $job = $script:RuntimeJob
        if ($null -eq $job -or -not $job.Handle.IsCompleted) { return }
        $script:RuntimeTimer.Stop(); $script:RuntimeJob = $null
        try {
            $result = @($job.Shell.EndInvoke($job.Handle)) -join ' '; Write-NebulaLog ($job.Title + ' : ' + $result)
            if ($job.Then) { $job.Shell.Dispose(); & $job.Then; return }
            Message ($job.Title + [Environment]::NewLine + $result + [Environment]::NewLine + 'Choisis l''option dans Graphiques puis Appliquer.') 'Runtimes Nebula Engine' 'Information'
        }
        catch { Write-NebulaLog ($job.Title + ' : échec ' + $_.Exception.Message); Message ($job.Title + ' : échec, rien n''a été écrit.' + [Environment]::NewLine + $_.Exception.Message) 'Runtimes Nebula Engine' 'Error' }
        finally { $job.Shell.Dispose() }
        Set-Page $job.Page
    })
    $script:RuntimeTimer.Start()
    Message ('Téléchargement de ' + $pkg.Title + ' lancé en arrière-plan. Nebula reste utilisable et te prévient à la fin.') 'Runtimes Nebula Engine' 'Information'
}

# Runs a prepared [PowerShell] in the background; one at a time, shares the lock of Install-VodkaRuntime.
function Start-NebulaJob($Shell,[string]$Title,[string]$ReturnPage,[string]$After) {
    $script:RuntimeJob = [pscustomobject]@{ Shell=$Shell; Handle=$Shell.BeginInvoke(); Title=$Title; Page=$ReturnPage; After=$After }
    $script:NebulaJobTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:NebulaJobTimer.Interval = [TimeSpan]::FromSeconds(2)
    $script:NebulaJobTimer.Add_Tick({
        $job = $script:RuntimeJob
        if ($null -eq $job -or -not $job.Handle.IsCompleted) { return }
        $script:NebulaJobTimer.Stop(); $script:RuntimeJob = $null; $script:RuntimeStatusCache = @{}
        try {
            $result = (@($job.Shell.EndInvoke($job.Handle)) | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
            if ($job.Shell.HadErrors -and $job.Shell.Streams.Error.Count -gt 0) { throw $job.Shell.Streams.Error[0].Exception }
            Write-NebulaLog ($job.Title + ' : ' + $result); Message ($job.Title + [Environment]::NewLine + $result + [Environment]::NewLine + $job.After) 'Nebula' 'Information'
        } catch { Write-NebulaLog ($job.Title + ' : échec ' + $_.Exception.Message); Message ($job.Title + ' : échec.' + [Environment]::NewLine + $_.Exception.Message) 'Nebula' 'Error' }
        finally { $job.Shell.Dispose() }
        Set-Page $job.Page
    })
    $script:NebulaJobTimer.Start()
}

# Every runtime the engine 0.7.6 can use, with the file and SHA-256 its own get-runtimes.ps1 pins.
$script:VodkaComponents = @(
    [pscustomobject]@{ Id='D3D12'; Label='Direct3D 12 Agility SDK'; Path='D3D12\D3D12Core.dll'; Sha='70A6D47D335B4A15180544C01A35B84474522A369DC582D85FE057313A3AEAA0'; For='all'; Use='Moteur Direct3D 12 récent utilisé par Nebula Engine.' }
    [pscustomobject]@{ Id='DLSS'; Label='NVIDIA DLSS 310.9.16 (upscaler)'; Path='dlss\nvngx_dlss.dll'; Sha='D00B5B0AB29C3CA101B70C3A5ECB3A01B7EF33766A3383A28A18623083E6123E'; For='rtx'; Use='Upscaler DLSS et DLAA.' }
    [pscustomobject]@{ Id='DLSSRR'; Label='NVIDIA DLSS Ray Reconstruction'; Path='dlss\nvngx_dlssd.dll'; Sha='B49435AE346F227FEAFE7BBE937D88277EA0EE7323975EC06488F377FDB46CEE'; For='rtx'; Use='Débruitage IA des reflets et éclairages en ray tracing.' }
    [pscustomobject]@{ Id='Streamline'; Label='NVIDIA Streamline + DLSS Frame Generation + Reflex'; Path='streamline\sl.interposer.dll'; Sha='B1D7395AEBD7B9722841D64DCF7433680020B6A8E421F851C16D5BA0C2182EDF'; For='rtx'; Use='Frame Generation DLSS et Reflex.' }
    [pscustomobject]@{ Id='MFG'; Label='MFG-Unlocker'; Path='mfg\MFGUnlocker.dll'; Sha='AE31D1D40AD47C017E7A61C94B40EE828475EBC544BF4A84711C70B7FA46DB7C'; For='rtx'; Use='Frame Generation 3×/4× sur RTX 20/30/40.' }
    [pscustomobject]@{ Id='DLSSINT8'; Label='DLSS INT8 Accelerator'; Path='dlss-int8\dlssg_sm86.dll'; Sha='898190FE1521027CD6B3A2A881A2558A993BE7DBF9C94EC90C6128E36F634A56'; For='rtx2030'; Use='Accélère DLSS sur RTX 20 et 30.' }
    [pscustomobject]@{ Id='FSR'; Label='AMD FidelityFX FSR'; Path='fsr\amd_fidelityfx_upscaler_dx12.dll'; Sha='AAD4FCCCCB29084A655F9A4F9F613BD22C8C03FB4A0F8840148CC6543B4CCACE'; For='all'; Use='Upscaler et Frame Generation AMD (toutes cartes).' }
    [pscustomobject]@{ Id='XeSS'; Label='Intel XeSS'; Path='xess\libxess.dll'; Sha='251659DD84A3E84DE67C886A4186E01F3ECA49B00641906FE38BB6B807E5D5B7'; For='all'; Use='Upscaler et Frame Generation Intel (toutes cartes).' }
    [pscustomobject]@{ Id='SDL3'; Label='SDL3 (fenêtre et manettes)'; Path='SDL3.dll'; Sha='66844F10251CC1C10619ED5D8E4E3224F564900EE6D69BA87D63DE782ADDAE40'; For='all'; Use='Manettes non Xbox et entrée SDL.' }
)

function Get-RuntimeFileState([string]$File,[string]$Sha) {
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) { return 'absent' }
    if ($null -eq $script:RuntimeStatusCache) { $script:RuntimeStatusCache = @{} }
    $item = Get-Item -LiteralPath $File
    $key = $File + '|' + $item.Length + '|' + $item.LastWriteTimeUtc.Ticks
    if (-not $script:RuntimeStatusCache.ContainsKey($key)) { $script:RuntimeStatusCache[$key] = $(if ((Get-FileSha256 $File) -ieq $Sha) { 'vérifié' } else { 'autre version' }) }
    return $script:RuntimeStatusCache[$key]
}

function Test-RuntimeWanted([string]$For) {
    $gpu = [string]$script:HardwareProfile.GpuName
    switch ($For) { 'rtx' { return [bool]$script:HardwareProfile.IsNvidiaRtx } 'rtx2030' { return ($gpu -match '(?i)RTX\s*(20|30)\d{2}') } default { return $true } }
}

function Get-RuntimeOverview {
    $rows = New-Object 'System.Collections.Generic.List[object]'
    foreach ($c in $script:VodkaComponents) {
        $state = Get-RuntimeFileState (Join-Path $script:CoreRoot $c.Path) $c.Sha
        [void]$rows.Add([pscustomobject]@{ Id=$c.Id; Label=$c.Label; Use=$c.Use; State=$state; Wanted=(Test-RuntimeWanted $c.For); Official=$true })
    }
    $nrId = if ([string]$script:HardwareProfile.GpuName -match '(?i)RTX\s*50\d{2}') { 'dlss-nr' } else { 'dlss-nr-compat' }
    foreach ($id in @($nrId)) {
        $p = $script:VodkaRuntimePackages[$id]
        $state = Get-RuntimeFileState (Join-Path (Join-Path $script:CoreRoot $p.Folder) $p.File) $p.Sha
        $use = 'DLSS 5 Neural Rendering (expérimental, ~711 Mo, coûte des FPS).'
        [void]$rows.Add([pscustomobject]@{ Id=$id; Label=$p.Title; Use=$use; State=$state; Wanted=[bool]$script:HardwareProfile.IsNvidiaRtx; Official=$false })
    }
    return $rows
}

# Installs the missing official runtimes with the engine's own get-runtimes.ps1 (its pins and signature checks).
# Only components whose file is absent are passed: a file already there, even another version, is kept.
function Install-MissingRuntimes {
    if ($null -ne $script:RuntimeJob) { Message 'Un téléchargement est déjà en cours.' 'Runtimes' 'Information'; return }
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant d''installer des runtimes.' 'Runtimes' 'Warning'; return }
    $script:RuntimeStatusCache = @{}
    $missing = @(Get-RuntimeOverview | Where-Object { $_.Official -and $_.Wanted -and $_.State -eq 'absent' } | ForEach-Object Id)
    if ($missing.Count -eq 0) { Message 'Tous les runtimes utiles à ta carte sont déjà là.' 'Runtimes' 'Information'; return }
    $scriptPath = Join-Path $script:CoreRoot 'scripts\get-runtimes.ps1'
    if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) { Message 'scripts\get-runtimes.ps1 manque dans le dossier Nebula Engine. Rien n''a été installé.' 'Runtimes' 'Warning'; return }
    $answer = [System.Windows.MessageBox]::Show($script:Window,('Installer depuis leurs éditeurs (NVIDIA, AMD, Intel, Microsoft, SDL) : ' + ($missing -join ', ') + ' ?' + [Environment]::NewLine + 'Nebula utilise le script officiel de Nebula Engine, qui vérifie chaque fichier (SHA-256 et signature). Seuls les runtimes absents sont installés.'),'Runtimes Nebula Engine',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Question)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript({
        param($ScriptText,$Destination,$Components)
        $ErrorActionPreference = 'Stop'
        $out = & ([scriptblock]::Create($ScriptText)) -Destination $Destination -Components $Components 6>&1
        ($out | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    }).AddArgument([IO.File]::ReadAllText($scriptPath)).AddArgument($script:CoreRoot).AddArgument([string[]]$missing)
    Start-NebulaJob $ps ('Runtimes : ' + ($missing -join ', ')) 'tools' ''
    Message ('Installation de ' + ($missing -join ', ') + ' lancée en arrière-plan.') 'Runtimes' 'Information'
}

# One click for people who do not want to touch settings: gets DLSS 5 Neural Rendering if it is missing
# (the engine's pinned source, SHA-256 checked), then applies the 'DLSS 5' profile. The settings before are kept
# in config-backups\avant-dlss5-* and Restore-BeforeDlss5 puts them back.
function Start-Dlss5Graphics {
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant de changer les graphismes.' 'Graphismes DLSS 5' 'Warning'; return }
    $hw = $script:HardwareProfile
    if (-not $hw.IsNvidiaRtx) { Message 'DLSS 5 demande une carte NVIDIA RTX. Sur ta carte, le profil Qualité donne la meilleure image possible.' 'Graphismes DLSS 5' 'Information'; return }
    if (-not (Test-Dlss5Viable)) {
        $answer = [System.Windows.MessageBox]::Show($script:Window,('DLSS 5 Neural Rendering est trop lourd pour ' + $hw.GpuName + ' (' + $hw.VramGb + ' Go) : mesuré sur une RTX 4060, 6 à 9 vraies images par seconde en 1440p, puis Nebula Engine le coupe faute de mémoire vidéo. Les routes et les passants se chargent alors en retard.' + [Environment]::NewLine + [Environment]::NewLine + 'Nebula applique à la place le profil le plus beau qui reste fluide sur ta carte : DLSS Qualité, textures nettes, distance de vue et foule complètes, reflets hauts, DLSS 5 coupé' + ', Frame Generation 2× si ta carte la gère. Tes réglages actuels sont sauvegardés.' + [Environment]::NewLine + [Environment]::NewLine + 'Appliquer ?'),'Graphismes DLSS 5',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Information)
        if ($answer -eq [System.Windows.MessageBoxResult]::Yes) { Apply-Dlss5Profile }
        return
    }
    $nr = Get-NeuralRenderingState
    $last = $null; try { $last = Get-LastSessionReport } catch { }
    if ($null -ne $last -and $last.NrDropped) {
        $go = [System.Windows.MessageBox]::Show($script:Window,('Attention : à ta dernière partie, Nebula Engine a coupé DLSS 5 au bout de quelques minutes, « mémoire vidéo insuffisante ». Sur ' + $hw.VramGb + ' Go, le modèle de DLSS 5 tient mal à côté du jeu.' + [Environment]::NewLine + [Environment]::NewLine + 'Nebula peut réessayer en libérant plus de mémoire (textures 2 niveaux en moins, réserve VRAM à 0, ray tracing coupé), sans garantie. Réessayer ?'),'Graphismes DLSS 5',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Warning)
        if ($go -ne [System.Windows.MessageBoxResult]::Yes) { return }
    }
    $scale = if ([int]$hw.VramGb -eq 0 -or [int]$hw.VramGb -le 8) { '25 %' } elseif ([int]$hw.VramGb -le 12) { '50 %' } else { '75 %' }
    $plan = 'DLSS 5 Neural Rendering activé (intensité ' + $scale + ' pour ' + $hw.VramGb + ' Go), DLSS, Frame Generation 2× si ta carte la gère, Reflex, image sans flou' + $(if ([int]$hw.VramGb -le 8) { ', ray tracing gardé (le couper casse l''éclairage des intérieurs)' } else { '' }) + '. Tes réglages actuels sont sauvegardés : un bouton les remet.'
    if ($nr.Ready) {
        $answer = [System.Windows.MessageBox]::Show($script:Window,('Appliquer les graphismes DLSS 5 ?' + [Environment]::NewLine + $plan + [Environment]::NewLine + [Environment]::NewLine + 'DLSS 5 est expérimental : il embellit l''image mais coûte des FPS et peut montrer des défauts (visages, reflets).'),'Graphismes DLSS 5',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Question)
        if ($answer -eq [System.Windows.MessageBoxResult]::Yes) { Apply-Dlss5Profile }
        return
    }
    $id = if ($hw.IsRtx50) { 'dlss-nr' } else { 'dlss-nr-compat' }
    $file = Join-Path (Join-Path $script:CoreRoot $script:VodkaRuntimePackages[$id].Folder) 'nvngx_dlssnr.dll'
    if (Test-Path -LiteralPath $file) { Message $nr.Hint 'Graphismes DLSS 5' 'Warning'; return }
    if ($nr.Hint -notmatch 'Il manque|il manque') { Message $nr.Hint 'Graphismes DLSS 5' 'Warning'; return }
    $answer = [System.Windows.MessageBox]::Show($script:Window,('Nebula va tout faire seul :' + [Environment]::NewLine + '1. télécharger DLSS 5 Neural Rendering (~711 Mo, même source et même empreinte SHA-256 que Nebula Engine), en arrière-plan;' + [Environment]::NewLine + '2. puis appliquer : ' + $plan + [Environment]::NewLine + [Environment]::NewLine + 'DLSS 5 est expérimental : il embellit l''image mais coûte des FPS. Continuer ?'),'Graphismes DLSS 5',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Question)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }
    Install-VodkaRuntime $id 'home' -NoPrompt -Then { Apply-Dlss5Profile }
}

function Apply-Dlss5Profile {
    $backupDir = $script:ConfigBackupPath
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $current = if (Test-Path -LiteralPath $script:SettingsPath) { Read-Ini $script:SettingsPath } else { @{} }
    if (-not $current.ContainsKey('neural_rendering_scale') -or $null -eq (Get-LastDlss5Backup)) {
        if (Test-Path -LiteralPath $script:SettingsPath) { Copy-Item -LiteralPath $script:SettingsPath -Destination (Join-Path $backupDir "avant-dlss5-$stamp.ini") }
        Copy-Item -LiteralPath $script:ConfigPath -Destination (Join-Path $backupDir "avant-dlss5-$stamp.json")
    }
    Set-Page 'graphics'
    Apply-GraphicsPreset 'DLSS 5'
    Apply-SharpImage
    if (Save-CurrentSettings) {
        $viable = Test-Dlss5Viable
        Write-NebulaLog $(if ($viable) { 'Graphismes DLSS 5 appliqués.' } else { 'Graphismes nets appliqués (DLSS 5 trop lourd pour cette carte).' })
        Set-Page 'home'
        Message $(if ($viable) { 'Graphismes DLSS 5 prêts. Lance le jeu : F10 > Graphics montre « Neural Rendering ». Si l''image ou les FPS ne te plaisent pas, bouton « Revenir à mes réglages d''avant » sur l''accueil.' } else { 'Graphismes nets appliqués, DLSS 5 coupé. Si tu préfères tes anciens réglages, bouton « Revenir à mes réglages d''avant » sur l''accueil.' }) 'Graphismes DLSS 5' 'Information'
    } else { Set-Page 'home' }
}

function Get-LastDlss5Backup {
    if (-not (Test-Path -LiteralPath $script:ConfigBackupPath)) { return $null }
    # The newest backup from before the first DLSS 5 profile: repeated clicks made backups of the DLSS 5 picture
    # itself (1.7.0 / 1.8.0). Only that profile writes neural_rendering_scale, so such a file is not « before ».
    foreach ($json in @(Get-ChildItem -LiteralPath $script:ConfigBackupPath -Filter 'avant-dlss5-*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
        $ini = [IO.Path]::ChangeExtension($json.FullName,'.ini')
        if (-not (Test-Path -LiteralPath $ini)) { return $json }
        $was = Read-Ini $ini
        if ([string]$was.neural_rendering -ne 'on' -and -not $was.ContainsKey('neural_rendering_scale')) { return $json }
    }
    return $null
}

function Test-Dlss5Viable {
    $hw = $script:HardwareProfile
    return [bool]($hw.IsNvidiaRtx -and [int]$hw.VramGb -ge 16)
}

function Restore-BeforeDlss5 {
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant de changer les graphismes.' 'Graphismes DLSS 5' 'Warning'; return }
    $json = Get-LastDlss5Backup
    if ($null -eq $json) { Message 'Aucune sauvegarde d''avant DLSS 5.' 'Graphismes DLSS 5' 'Information'; return }
    $ini = [IO.Path]::ChangeExtension($json.FullName,'.ini')
    $answer = [System.Windows.MessageBox]::Show($script:Window,('Remettre tes réglages du ' + $json.LastWriteTime.ToString('dd/MM HH:mm') + ' (avant DLSS 5) ? Les réglages actuels sont sauvegardés eux aussi.'),'Graphismes DLSS 5',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Question)
    if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return }
    try {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        if (Test-Path -LiteralPath $script:SettingsPath) { Copy-Item -LiteralPath $script:SettingsPath -Destination (Join-Path $script:ConfigBackupPath "avec-dlss5-$stamp.ini") }
        Copy-Item -LiteralPath $script:ConfigPath -Destination (Join-Path $script:ConfigBackupPath "avec-dlss5-$stamp.json")
        if (Test-Path -LiteralPath $ini) { Copy-Item -LiteralPath $ini -Destination $script:SettingsPath -Force }
        $old = Get-Content -LiteralPath $json.FullName -Raw | ConvertFrom-Json
        foreach ($p in @($old.launch.PSObject.Properties)) { $script:Config.launch | Add-Member -NotePropertyName $p.Name -NotePropertyValue $p.Value -Force }
        Save-Json $script:ConfigPath $script:Config
        Rename-Item -LiteralPath $json.FullName -NewName ($json.Name -replace '^avant-dlss5-','restauré-avant-dlss5-')
        if (Test-Path -LiteralPath $ini) { Rename-Item -LiteralPath $ini -NewName ((Split-Path -Leaf $ini) -replace '^avant-dlss5-','restauré-avant-dlss5-') }
        $script:Ini = Read-Ini $script:SettingsPath
        Write-NebulaLog 'Réglages d''avant DLSS 5 remis.'
        Set-Page 'graphics'; Set-Page 'home'
        Message 'Tes réglages d''avant DLSS 5 sont remis.' 'Graphismes DLSS 5' 'Information'
    } catch { Message ('Retour impossible : ' + $_.Exception.Message) 'Graphismes DLSS 5' 'Error' }
}

# Reflex 2 Frame Warp (the engine 0.7.4+): RTX, nvngx_latewarp.dll in dlss\ or streamline\, an upscaler; DLSS FG only.
function Get-FrameWarpState {
    $hw = $script:HardwareProfile
    $dll = @((Join-Path $script:CoreRoot 'dlss\nvngx_latewarp.dll'),(Join-Path $script:CoreRoot 'streamline\nvngx_latewarp.dll')) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $hw.IsNvidiaRtx) { return [pscustomobject]@{ Ready=$false; Installable=$false; Hint='Indisponible : Reflex 2 Frame Warp demande une NVIDIA RTX.' } }
    if (-not $dll) { return [pscustomobject]@{ Ready=$false; Installable=$false; Hint='Ta carte est compatible, mais nvngx_latewarp.dll (signé NVIDIA) manque dans le dossier dlss. Nebula ne le télécharge plus : sa source n''est plus sûre.' } }
    return [pscustomobject]@{ Ready=$true; Installable=$false; Hint='Expérimental (Nebula Engine Beta) : tourne la vue 3D vers ta visée juste avant l''affichage, HUD intact. Demande un upscaler; marche seul ou avec la Frame Generation DLSS, pas avec celle de FSR/XeSS.' }
}

# Reads the engine's own log of the last session Nebula started and says what held the frame rate back:
# the card (time waiting for the GPU), the processor (time preparing frames), or the card's memory.
$script:SessionReportCache = $null
function Get-LastSessionReport {
    if ([string]::IsNullOrWhiteSpace([string]$script:LogPath) -or -not (Test-Path -LiteralPath $script:LogPath)) { return $null }
    $log = Get-ChildItem -LiteralPath $script:LogPath -Filter 'vodka-*.stderr.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -eq $log -or $log.Length -lt 1024) { return $null }
    $stamp = $log.FullName + '|' + $log.Length + '|' + $log.LastWriteTimeUtc.Ticks
    if ($null -ne $script:SessionReportCache -and $script:SessionReportCache.Stamp -eq $stamp) { return $script:SessionReportCache.Report }
    $report = Read-LastSessionReport $log
    $script:SessionReportCache = [pscustomobject]@{ Stamp = $stamp; Report = $report }
    return $report
}

# --- After each game: what went wrong, one correction tried at the next launch, then checked on that game ---------
# A correction is only a variable given to the engine for the launch: settings.ini and runtime-config.json are never
# written. One stutter correction at a time, so the next game tells whether it helped; one that did not is dropped.
$script:CareFixes = [ordered]@{
    'reflex-on'       = @{ Title='Reflex sur « Activé » au lieu de « Boost »'; Env=@{ LARP_REFLEX='on' }; Hitch=@('reflex_ms'); Crash=@()
                           Need={ [string]$script:Ini.reflex -eq 'boost' } }
    'images-2x'       = @{ Title='Frame Generation à 2x au lieu de 3x ou 4x'; Env=@{ LARP_FRAME_GENERATION='2x'; LARP_MFG_UNLOCKER=$null; NEBULA_MFG_FIXED=$null }; Hitch=@('gpu_wait_ms','present_ms'); Crash=@('gpu','freeze')
                           Need={ [string]$script:Ini.frame_generator -eq 'dlss' -and ([string]$script:Ini.frame_generation -in @('3x','4x') -or [bool]$script:Config.launch.useMfgUnlocker) -and ($script:HardwareProfile.IsRtx40 -or $script:HardwareProfile.NativeMfg) } }
    'images-coupees'  = @{ Title='Frame Generation coupée'; Env=@{ LARP_FRAME_GENERATION='off'; LARP_MFG_UNLOCKER=$null; NEBULA_MFG_FIXED=$null }; Hitch=@(); Crash=@('gpu')
                           Need={ [string]$script:Ini.frame_generation -in @('2x','3x','4x') } }
    'dessin-prioritaire' = @{ Title='Commandes de dessin prioritaires sur le processeur'; Env=@{ LARP_RECORD_PRIORITY='1' }; Hitch=@('thin_wait_ms','prep_ms'); Crash=@()
                           Need={ -not [bool]$script:Config.launch.recordPriority -and (Test-EngineFeature 'LARP_RECORD_PRIORITY') } }
    'shaders-avant'   = @{ Title='Shaders préparés avant de jouer'; Env=@{ LARP_LAZY_PIPELINES='0' }; Hitch=@('pso_wait_ms'); Crash=@()
                           Need={ [bool]$script:Config.launch.lazyPipelines } }
    'garde-liste'     = @{ Title='Garde anti-crash du jeu'; Env=@{ LARP_INSTANCE_LIST_GUARD='1' }; Hitch=@(); Crash=@('game')
                           Need={ -not [bool]$script:Config.launch.instanceListGuard -and (Test-EngineFeature 'LARP_INSTANCE_LIST_GUARD') } }
    'sans-mods'       = @{ Title='Partie sans aucun mod'; Env=@{ LARP_NO_MODS='1' }; Hitch=@(); Crash=@('mod')
                           Need={ [bool]$script:LocalSettings.modsEnabled } }
}
$script:CareMinutes = 5.0
$script:CareNote = $null

function Read-CareNote {
    if ($null -ne $script:CareNote) { return $script:CareNote }
    $note = [pscustomobject]@{ auto=$false; reviewed=''; launchLog=''; launchIds=@(); said=@(); offer=$null; items=@() }
    $file = Join-Path $script:AppDataPath 'bilan-parties.json'
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        try {
            $kept = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($name in @('auto','reviewed','launchLog','offer')) { if ($null -ne $kept.$name) { $note.$name = $kept.$name } }
            foreach ($name in @('launchIds','said','items')) { $note.$name = @($kept.$name | Where-Object { $null -ne $_ }) }
        } catch { Write-NebulaLog ('Bilan des parties illisible, repris à zéro : ' + $_.Exception.Message) }
    }
    $note.items = @($note.items | Where-Object { $script:CareFixes.Contains([string]$_.id) })
    $script:CareNote = $note
    return $note
}
function Save-CareNote { try { Save-Json (Join-Path $script:AppDataPath 'bilan-parties.json') $script:CareNote } catch { Write-NebulaLog ('Bilan des parties non enregistré : ' + $_.Exception.Message) } }

# The corrections of the next launch: those on trial or kept that the settings still call for.
function Get-CareActive {
    $note = Read-CareNote
    return @($note.items | Where-Object { $_.state -in @('trial','kept') -and (& $script:CareFixes[[string]$_.id].Need) })
}

# The correction to try for these causes, the first one neither in use, nor found useless, nor refused this week.
function Find-CareFix([string]$Kind,[string[]]$Causes) {
    $note = Read-CareNote
    foreach ($cause in $Causes) {
        foreach ($id in $script:CareFixes.Keys) {
            $fix = $script:CareFixes[$id]
            if (@($fix[$Kind]) -notcontains $cause) { continue }
            $was = @($note.items | Where-Object { $_.id -eq $id })[0]
            if ($null -ne $was -and ($was.state -ne 'refused' -or [DateTime]$was.at -gt (Get-Date).AddDays(-7))) { continue }
            if (& $fix.Need) { return [pscustomobject]@{ id=$id; kind=$Kind; cause=$cause } }
        }
    }
    return $null
}

function Add-CareItem($Offer,[string]$State) {
    $note = Read-CareNote
    $note.items = @($note.items | Where-Object { $_.id -ne $Offer.id }) + [pscustomobject]@{ id=[string]$Offer.id; kind=[string]$Offer.kind; cause=[string]$Offer.cause; state=$State; before=$Offer.before; fps=$Offer.fps; after=$null; games=0; at=(Get-Date).ToString('o') }
    $note.offer = $null; Save-CareNote
    Write-NebulaLog ('Bilan des parties : ' + $script:CareFixes[[string]$Offer.id].Title + ' -> ' + $State)
}

# Reads the last game once: checks the correction it was played with, then looks for the next one.
function Update-CareReview($Session) {
    $note = Read-CareNote
    if ((Get-GameProcess).Count -gt 0) { return }
    $log = Get-ChildItem -LiteralPath $script:LogPath -Filter 'vodka-*.stderr.log' -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 0 } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -eq $log -or $note.reviewed -eq $log.Name) { return }
    $crash = $null
    $all = Get-RecentLogCrashes
    if ($all.Count -gt 0 -and $all[$all.Count - 1].When -eq $log.LastWriteTime) { $crash = $all[$all.Count - 1] }
    $minutes = 0.0; $total = 0; $rate = 0.0; $fps = 0.0; $causes = @()
    if ($null -ne $Session -and $Session.When -eq $log.LastWriteTime) {
        $minutes = [double]$Session.PlayMinutes; $fps = [double]$Session.AvgFps
        foreach ($k in $Session.PlayCauses.Keys) { $total += [int]$Session.PlayCauses[$k] }
        if ($minutes -gt 0) { $rate = [Math]::Round($total / $minutes,1) }
        $causes = @($Session.PlayCauses.GetEnumerator() | Where-Object { $_.Key -ne 'other' -and $_.Value -ge 20 -and $_.Value -ge 0.25 * $total } | Sort-Object Value -Descending | ForEach-Object { [string]$_.Key })
    }
    $said = New-Object 'System.Collections.Generic.List[string]'
    $played = @(); if ([string]$note.launchLog -eq $log.Name) { $played = @($note.launchIds) }
    foreach ($item in @($note.items | Where-Object { $_.state -eq 'trial' -and $played -contains $_.id })) {
        $title = $script:CareFixes[[string]$item.id].Title
        if ($item.kind -eq 'Crash') {
            if ($null -ne $crash -and $crash.Cause -eq $item.cause) { $item.state = 'useless'; [void]$said.Add($title + ' : le même crash est revenu, correction retirée.') }
            elseif ($null -eq $crash -and $minutes -ge 10) {
                $item.games = [int]$item.games + 1
                if ($item.games -ge 3) { $item.state = 'kept'; [void]$said.Add($title + ' : 3 parties sans ce crash, correction gardée.') }
                else { [void]$said.Add($title + ' : ' + $item.games + ' partie(s) sans ce crash. Il en faut 3 pour la garder.') }
            }
        } elseif ($null -ne $crash) { [void]$said.Add($title + ' : la partie a crashé, essai à refaire.') }
        elseif ($minutes -lt $script:CareMinutes) { [void]$said.Add($title + ' : partie trop courte pour juger, essai à refaire.') }
        else {
            $item.after = $rate
            $figures = ('{0:0.#} saccades par minute avant, {1:0.#} après ; {2:0} vraies images par seconde avant, {3:0} après' -f [double]$item.before,$rate,[double]$item.fps,$fps)
            # Two games are never the same drive: only a clear change counts, and not one paid for in frames.
            if ($rate -le 0.7 * [double]$item.before -and $fps -ge 0.9 * [double]$item.fps) { $item.state = 'kept'; [void]$said.Add($title + ' : ça aide (' + $figures + '), correction gardée.') }
            else { $item.state = 'useless'; [void]$said.Add($title + ' : ça n''aide pas (' + $figures + '), correction retirée.') }
        }
    }
    $note.offer = $null; $offer = $null
    if ($null -ne $crash) {
        # The driver setting is a repair of its own, with its button on this page: it comes before any trial.
        if ($crash.Cause -eq 'gpu' -and (Get-ShaderHeapState) -eq 'missing') { [void]$said.Add('Le réglage NVIDIA anti-crash a disparu : remets-le avec le bouton plus bas, avant d''essayer autre chose.') }
        elseif ($crash.Cause -eq 'memory-lock' -and [string]$script:VodkaVersion -like '1.*') { [void]$said.Add('Le moteur installé maintenant corrige cette cause.') }
        else { $offer = Find-CareFix 'Crash' @([string]$crash.Cause) }
        if ($null -eq $offer -and $said.Count -eq 0) { [void]$said.Add('Pas de correction automatique connue pour ce crash. Sa cause est détaillée plus bas.') }
    } elseif ($minutes -ge $script:CareMinutes -and $rate -ge 1 -and @($note.items | Where-Object { $_.kind -eq 'Hitch' -and $_.state -eq 'trial' }).Count -eq 0) {
        $offer = Find-CareFix 'Hitch' $causes
        if ($null -eq $offer -and $causes.Count -gt 0) { [void]$said.Add($(if (@($note.items | Where-Object { $_.kind -eq 'Hitch' -and $_.cause -eq $causes[0] }).Count -gt 0) { 'Pas d''autre correction à essayer pour cette cause.' } else { 'Pas de correction automatique pour cette cause. ' + $script:HitchCauseText[$causes[0]][2] })) }
    }
    if ($null -ne $offer) { $offer | Add-Member -NotePropertyName before -NotePropertyValue $rate; $offer | Add-Member -NotePropertyName fps -NotePropertyValue $fps }
    $head = $(if ($null -ne $crash) { 'Ta dernière partie a crashé : ' + $(switch ($crash.Cause) { 'gpu' { 'la carte graphique ou son pilote a cessé de répondre.' } 'freeze' { 'le jeu est resté bloqué trop longtemps.' } 'mod' { 'un mod est en cause (' + $crash.Mod + ').' } 'game' { 'l''erreur vient du code du jeu.' } 'memory-lock' { 'le ray tracing du moteur a ouvert une donnée disparue.' } default { 'l''erreur vient de ' + $crash.Module + '.' } }) }
              elseif ($minutes -lt $script:CareMinutes) { '' }
              elseif ($rate -lt 1) { 'Ta dernière partie était propre : ' + $total + ' saccades en ' + [Math]::Round($minutes) + ' minutes de jeu.' }
              else { 'Ta dernière partie : ' + $total + ' saccades en ' + [Math]::Round($minutes) + ' minutes de jeu, à ' + [Math]::Round($fps) + ' vraies images par seconde' + $(if ($causes.Count -gt 0) { ', surtout à cause de : ' + $script:HitchCauseText[$causes[0]][0] + '.' } else { ', sans cause principale.' }) })
    $note.said = @(@($head) + @($said) | Where-Object { $_ }); $note.reviewed = $log.Name; $note.offer = $offer
    Save-CareNote
    foreach ($line in $note.said) { Write-NebulaLog ('Bilan de la partie : ' + $line) }
    if ($null -ne $offer -and [bool]$note.auto) { Add-CareItem $offer 'trial' }
}

function Show-CareCard {
    if ($null -eq $script:CareHost) { return }
    $script:CareHost.Children.Clear()
    $note = Read-CareNote; $active = Get-CareActive
    if (@($note.said).Count -eq 0 -and $null -eq $note.offer -and @($active).Count -eq 0) { return }
    $p=Panel 18 '#8B6CFF'; $s=New-Object System.Windows.Controls.StackPanel
    $lines=@($note.said)
    [void]$s.Children.Add((Txt $(if ($lines.Count -gt 0) { $lines[0] } else { 'Corrections de Nebula' }) 16 '#FFFFFF' 'SemiBold'))
    foreach ($line in @($lines | Select-Object -Skip 1)) { $t=Txt $line 13 '#D8E0E9'; $t.TextWrapping='Wrap'; $t.Margin=[System.Windows.Thickness]::new(0,4,0,0); [void]$s.Children.Add($t) }
    if ($null -ne $note.offer) {
        $t=Txt ('Essayer à la prochaine partie : ' + $script:CareFixes[[string]$note.offer.id].Title + ' ?') 14 '#FFFFFF' 'SemiBold'; $t.TextWrapping='Wrap'; $t.Margin=[System.Windows.Thickness]::new(0,12,0,0); [void]$s.Children.Add($t)
        $t=Txt 'Tes réglages ne sont pas modifiés. Nebula compare ensuite les deux parties et retire la correction si elle n''aide pas. Pendant l''essai, cette option ne bouge pas dans F10.' 12 '#A0ADBF'; $t.TextWrapping='Wrap'; $t.Margin=[System.Windows.Thickness]::new(0,3,0,10); [void]$s.Children.Add($t)
        $row=New-Object System.Windows.Controls.StackPanel; $row.Orientation='Horizontal'
        $yes=Button 'Oui' { Add-CareItem (Read-CareNote).offer 'trial'; Show-CareCard } $true; $yes.Margin=[System.Windows.Thickness]::new(0,0,8,0); $yes.Padding=[System.Windows.Thickness]::new(28,9,28,9)
        $no=Button 'Non' { Add-CareItem (Read-CareNote).offer 'refused'; Show-CareCard }; $no.Margin=[System.Windows.Thickness]::new(0); $no.Padding=[System.Windows.Thickness]::new(24,9,24,9)
        [void]$row.Children.Add($yes); [void]$row.Children.Add($no); [void]$s.Children.Add($row)
    }
    foreach ($item in @($active)) {
        $line=New-Object System.Windows.Controls.DockPanel; $line.Margin=[System.Windows.Thickness]::new(0,12,0,0)
        $id=[string]$item.id
        $off=Button 'Retirer' ({ Remove-CareItem $id }.GetNewClosure()); $off.Margin=[System.Windows.Thickness]::new(12,0,0,0); $off.Padding=[System.Windows.Thickness]::new(16,6,16,6); [System.Windows.Controls.DockPanel]::SetDock($off,'Right'); [void]$line.Children.Add($off)
        $t=Txt ($script:CareFixes[$id].Title + $(if ($item.state -eq 'kept') { ' : gardée, active à chaque partie.' } else { ' : à l''essai à la prochaine partie.' })) 13 '#C4B0FF' 'SemiBold'; $t.VerticalAlignment='Center'; $t.TextWrapping='Wrap'; [void]$line.Children.Add($t)
        [void]$s.Children.Add($line)
    }
    $auto=New-Object System.Windows.Controls.CheckBox; $auto.Content='Corriger tout seul, sans me demander'; $auto.IsChecked=[bool]$note.auto; $auto.Margin=[System.Windows.Thickness]::new(0,14,0,0); $auto.FontSize=13
    $auto.Foreground=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(216,224,233))
    $auto.Add_Click({ param($sender,$e) $n=Read-CareNote; $n.auto=[bool]$sender.IsChecked; if ($n.auto -and $null -ne $n.offer) { Add-CareItem $n.offer 'trial' } else { Save-CareNote }; Show-CareCard })
    [void]$s.Children.Add($auto)
    $p.Child=$s; [void]$script:CareHost.Children.Add($p)
}
function Remove-CareItem([string]$Id) {
    foreach ($item in @((Read-CareNote).items | Where-Object { $_.id -eq $Id })) { $item.state='refused'; $item.at=(Get-Date).ToString('o') }
    Save-CareNote; Show-CareCard
}

# What the launch adds for the corrections in use, and the note of which ones this game is played with.
function Add-CareEnvironment($Environment,[string]$LogName) {
    $active = @(Get-CareActive); $note = Read-CareNote
    foreach ($item in $active) {
        $fix = $script:CareFixes[[string]$item.id]
        foreach ($name in $fix.Env.Keys) { $Environment[$name] = $fix.Env[$name] }
        Write-NebulaLog ('Correction de Nebula pour cette partie : ' + $fix.Title)
    }
    $note.launchLog = $LogName; $note.launchIds = @($active | ForEach-Object { [string]$_.id }); $note.offer = $null
    Save-CareNote
}

# Once the game Nebula started has ended, its window comes back with the review of that game.
function Start-CareWatch($Process) {
    if ($null -ne $script:CareTimer) { $script:CareTimer.Stop() }
    $script:CareProcess = $Process
    $script:CareTimer = New-Object System.Windows.Threading.DispatcherTimer; $script:CareTimer.Interval = [TimeSpan]::FromSeconds(3)
    $script:CareTimer.Add_Tick({
        try {
            if ($null -ne $script:CareProcess -and -not $script:CareProcess.HasExited) { return }
            if ((Get-GameProcess).Count -gt 0) { return }
            $script:CareTimer.Stop(); $script:CareProcess = $null
            try { Set-NebulaCardUse $false } catch { }
            if ([string]$script:Window.WindowState -eq 'Minimized') { $script:Window.WindowState = 'Normal' }
            Set-Page 'home'
        } catch { $script:CareTimer.Stop(); Write-NebulaLog ('Bilan de la partie impossible : ' + $_.Exception.Message) }
    })
    $script:CareTimer.Start()
}
$script:CareHost=$null; $script:CareTimer=$null; $script:CareProcess=$null

$script:HitchCauseText = @{
    present_ms   = @('Affichage','l''image attend son tour pour l''écran (V-Sync, Frame Generation, rythme de l''écran)','Une limite de FPS un peu sous la fréquence de l''écran ou G-Sync aide; ce n''est pas une question de VRAM.')
    thin_wait_ms = @('Commandes de dessin','le processeur traduit les commandes du jeu pour la carte, et l''image les attend','Plus il y a d''objets, plus c''est long : foule et trafic plus bas, et pas de programme lourd ouvert pendant le jeu.')
    prep_ms      = @('Processeur','le processeur a mis trop longtemps à préparer l''image (scripts, trafic, piétons)','Foule et trafic plus bas, et pas de programme lourd ouvert pendant le jeu.')
    gpu_wait_ms  = @('Carte graphique','la carte graphique était encore occupée sur l''image d''avant','DLSS en Équilibré, reflets ou ombres un cran plus bas.')
    reflex_ms    = @('Reflex','NVIDIA Reflex a retenu l''image pour garder une latence basse','Normal en petit nombre; si c''est fréquent, Reflex « on » au lieu de « boost ».')
    pso_wait_ms  = @('Shaders','un shader se préparait (premier passage dans un lieu)','Disparaît en rejouant au même endroit; laisse la préparation des pipelines en Équilibré.')
    copies_ms    = @('Copies mémoire','des données passaient vers la carte graphique','Signe de VRAM serrée : garde-fou VRAM ou textures un niveau plus bas.')
    heapfeed_ms  = @('Mémoire de la carte','Nebula Engine réorganisait la mémoire de la carte','Signe de VRAM serrée : garde-fou VRAM.')
    other        = @('Autre','aucune partie de l''image n''a pris plus de 5 ms seule','Rien de précis à régler.')
}

# the engine's crashes.log: one block per crash ("unix time N, process P", "unhandled exception CODE at MODULE+OFFSET", a stack).
# Tells whether a mod module (Zenix, ViceHook, Menyoo) is on the crashing stack or only the game's own code.
function Restore-RayTracing {
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant de changer le ray tracing.' 'Ray tracing' 'Warning'; return }
    New-Item -ItemType Directory -Path $script:ConfigBackupPath -Force | Out-Null
    Copy-Item -LiteralPath $script:ConfigPath -Destination (Join-Path $script:ConfigBackupPath ('launcher-config-avant-rt-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json'))
    $script:Config.launch.rt = 'hardware'
    Save-Json $script:ConfigPath $script:Config
    if ($script:Controls.ContainsKey('rt')) { Select-Combo $script:Controls.rt 'hardware' }
    Write-NebulaLog 'Ray tracing remis en Matériel (bouton de l''accueil); copie de la configuration d''avant dans config-backups.'
    Message 'Ray tracing remis en « Matériel » pour la prochaine partie. Le reste de tes réglages ne change pas; la configuration d''avant est copiée dans config-backups.' 'Ray tracing'
    Set-Page 'home'
}

# What stopped the game, told from the end of one engine log. $null: the session ended without a crash.
# Cause: memory-lock (a missing resource opened by the ray tracing compaction, fixed in Nebula Fusion), freeze (the
# title's own watchdog, which writes to address 0 when a thread stays blocked), gpu, mod, game, engine, other.
function Get-LogCrash([string]$Text) {
    $at = [regex]::Match($Text,'unhandled exception (0x[0-9a-fA-F]+) at ([^+\s]+)\+(0x[0-9a-fA-F]+)(?: \((read|write) (0x[0-9a-fA-F]+))?')
    if (-not $at.Success) {
        if ($Text -match 'ERROR larp_gpu[^\r\n]*device removed') { return [pscustomobject]@{ Cause='gpu'; Module='carte graphique'; Mod='' } }
        return $null
    }
    $module = $at.Groups[2].Value; $offset = $at.Groups[3].Value
    $frames = @([regex]::Matches($Text.Substring($at.Index),'(?m)^\s+#(\d+)\s+([^+\s]+)\+(0x[0-9a-fA-F]+)'))
    $stack = New-Object 'System.Collections.Generic.List[object]'
    foreach ($f in $frames) { if ($stack.Count -gt 0 -and $f.Groups[1].Value -eq '0') { break }; [void]$stack.Add($f) }
    $mod = @($stack | ForEach-Object { $_.Groups[2].Value } | Where-Object { $_ -match '(?i)viper|zenix|kerosene|vicehook|menyoo|mfgunlocker|rtxmfg|\.asi$' } | Select-Object -First 1)
    $cause = if ($module -like 'vodka*' -and @($stack | Where-Object { $_.Groups[2].Value -like 'larp-image*' -and $_.Groups[3].Value -eq '0x51aae3' }).Count -gt 0) { 'memory-lock' }
             elseif ($mod.Count -gt 0) { 'mod' }
             elseif ($module -like 'larp-image*' -and $at.Groups[4].Value -eq 'write' -and $at.Groups[5].Value -eq '0x0' -and @('0x2215c35','0x29e0880') -contains $offset) { 'freeze' }
             elseif ($module -like 'larp-image*') { 'game' }
             elseif ($module -match '(?i)^(vodka|larp)') { 'engine' }
             elseif ($module -match '(?i)^(nvwgf2|nvoglv|nvgpucomp|amdxc|atidxx|igd)') { 'gpu' }
             else { 'other' }
    return [pscustomobject]@{ Cause=$cause; Module=$module; Mod=$(if ($mod.Count -gt 0) { [string]$mod[0] } else { '' }) }
}

# The crashes of the last seven days, read in the engine's logs (crashes.log is not written any more by every engine).
$script:LogCrashCache = @{}
function Get-RecentLogCrashes {
    $found = New-Object 'System.Collections.Generic.List[object]'
    $since = (Get-Date).AddDays(-7)
    foreach ($log in @(Get-ChildItem -LiteralPath $script:LogPath -Filter 'vodka-*.stderr.log' -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $since -and $_.Length -gt 0 } | Sort-Object LastWriteTime)) {
        $key = $log.Name + '|' + $log.Length
        if (-not $script:LogCrashCache.ContainsKey($key)) {
            $crash = $null
            try {
                $fs = [IO.FileStream]::new($log.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
                try { if ($fs.Length -gt 262144) { [void]$fs.Seek(-262144,[IO.SeekOrigin]::End) }; $text = [IO.StreamReader]::new($fs,[Text.Encoding]::UTF8).ReadToEnd() } finally { $fs.Dispose() }
                $crash = Get-LogCrash ($text -replace ([string][char]27 + '\[[0-9;]*m'),'')
            } catch { Write-NebulaLog ('Journal illisible pour les crashs : ' + $log.Name) }
            $script:LogCrashCache[$key] = $crash
        }
        $c = $script:LogCrashCache[$key]
        if ($null -ne $c) { [void]$found.Add([pscustomobject]@{ When=$log.LastWriteTime; Cause=$c.Cause; Module=$c.Module; Mod=$c.Mod }) }
    }
    return ,$found
}

function Get-CrashSummary {
    $recentLogs = Get-RecentLogCrashes
    if ($recentLogs.Count -gt 0) {
        $last = $recentLogs[$recentLogs.Count - 1]
        $where = switch ($last.Cause) {
            'memory-lock' { 'pendant le ray tracing : le moteur a ouvert une donnée 3D qui n''existait plus' }
            'freeze'      { 'le jeu est resté bloqué trop longtemps et s''est fermé lui-même' }
            'gpu'         { 'la carte graphique ou son pilote a cessé de répondre' }
            'mod'         { 'dans un mod (' + $last.Mod + ')' }
            'game'        { 'dans le code du jeu lui-même, aucun mod dans la pile' }
            'engine'      { 'dans le moteur' }
            default       { 'dans ' + $last.Module }
        }
        $fixed = ([string]$script:EngineName -in @('Nebula Fusion','Ancien moteur') -or [string]$script:VodkaVersion -like '1.*')
        $tip = switch ($last.Cause) {
            'memory-lock' { if ($fixed) { 'Le moteur choisi corrige cette cause.' } else { 'Nebula Fusion corrige cette cause : page Moteur, « Utiliser ce moteur ».' } }
            'freeze'      { 'Coupe le MFG-Unlocker s''il est actif, et ferme les programmes lourds avant de jouer.' }
            'gpu'         { if ((Get-ShaderHeapState) -eq 'missing') { 'Le réglage NVIDIA de mémoire des shaders a disparu : remets-le avec le bouton de l''accueil.' } else { 'Ferme les programmes lourds avant de jouer. Si ça revient, coupe la Frame Generation pour une partie : on saura si elle est en cause.' } }
            'mod'         { 'Retire ce mod pour une partie : on saura s''il est en cause.' }
            default       { 'Note ce que tu faisais juste avant : cette cause n''a pas encore de correction connue.' }
        }
        return [pscustomobject]@{ Total=$recentLogs.Count; Week=$recentLogs.Count; Last=$last.When; Where=$where; Tip=$tip; Cause=$last.Cause }
    }
    $file = Join-Path ([string]$script:Config.paths.dataDir) '7952987A\crashes.log'
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    $crashes = New-Object 'System.Collections.Generic.List[object]'
    $cur = $null
    foreach ($line in [IO.File]::ReadLines($file)) {
        if ($line -match '^unix time (\d+), process (\d+)') {
            $cur = [pscustomobject]@{ When=[DateTimeOffset]::FromUnixTimeSeconds([long]$Matches[1]).LocalDateTime; Module=''; Mods=New-Object 'System.Collections.Generic.List[string]' }
            [void]$crashes.Add($cur)
        } elseif ($null -ne $cur -and $line -match 'unhandled exception (0x[0-9a-fA-F]+) at ([^+\s]+)') {
            $cur.Module = $Matches[2]
        } elseif ($null -ne $cur -and $line -match '^\s+#\d+\s+([^+\s]+)\+') {
            $m = $Matches[1]
            if ($m -match '(?i)zenix|kerosene|vicehook|menyoo|\.asi$' -and -not $cur.Mods.Contains($m)) { [void]$cur.Mods.Add($m) }
        }
    }
    if ($crashes.Count -eq 0) { return $null }
    $recent = @($crashes | Where-Object { $_.When -gt (Get-Date).AddDays(-7) })
    $last = $crashes[$crashes.Count - 1]
    $where = if ($last.Mods.Count -gt 0) { 'un mod est dans la pile du crash (' + ($last.Mods -join ', ') + ')' }
             elseif ($last.Module -like 'larp-image*') { 'dans le code du jeu lui-même, aucun mod dans la pile' }
             elseif ($last.Module -like 'vodka*' -or $last.Module -like 'larp*') { 'dans Nebula Engine' }
             else { 'dans ' + $last.Module }
    $tip = if ($last.Mods.Count -gt 0) { 'Note ce que tu faisais dans le menu juste avant et dis-le : le mod en cause est connu.' }
           elseif (-not [bool]$script:Config.launch.instanceListGuard) { 'Essaie la case « Garde anti-crash : liste d''instances » (Graphiques > Performances). Elle corrige un débordement connu du jeu 1.0.2.1, une des causes possibles de crash dans le code du jeu : ce n''est pas prouvé que ce soit le tien.' }
           else { 'Le garde anti-crash est déjà actif : ce crash a une autre cause dans le jeu.' }
    return [pscustomobject]@{ Total=$crashes.Count; Week=$recent.Count; Last=$last.When; Where=$where; Tip=$tip; Cause='' }
}

function Read-LastSessionReport($log) {
    $fps = New-Object 'System.Collections.Generic.List[double]'; $prep = New-Object 'System.Collections.Generic.List[double]'
    $gpuWait = New-Object 'System.Collections.Generic.List[double]'; $hitches = 0; $cardMb = 0; $budgetMb = 0
    $nrDropped = $false; $nrOn = $false; $lowRamMb = 0; $maxGenerated = 0; $nrModel = ''; $rtOff = $false; $nrPaused = ''
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $causeKeys = @('present_ms','thin_wait_ms','prep_ms','gpu_wait_ms','reflex_ms','pso_wait_ms','copies_ms','heapfeed_ms')
    $causeCount = @{}; $causeMs = @{}; foreach ($k in $causeKeys + @('other')) { $causeCount[$k] = 0; $causeMs[$k] = 0.0 }
    $estGb = 0.0
    $playMinutes = 0.0; $playAt = [DateTime]::MinValue; $playCount = @{}; foreach ($k in $causeCount.Keys) { $playCount[$k] = 0 }
    $slowLists = 0; $slowWork = 0.0; $slowQueue = 0.0; $slowIdle = 0.0
    $logLines = New-Object 'System.Collections.Generic.List[string]'
    $fs = [IO.FileStream]::new($log.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
    try { $sr = [IO.StreamReader]::new($fs); while ($null -ne ($l0 = $sr.ReadLine())) { $logLines.Add($l0) } } finally { $fs.Dispose() }
    foreach ($raw in $logLines) {
        if ($raw.IndexOf('larp_gpu::',[StringComparison]::Ordinal) -lt 0) { continue }
        $line = $raw -replace "`e\[[0-9;]*m",''
        if ($line -match 'larp_gpu::host: ([0-9.]+) fps, [0-9.]+ ms/frame \(([0-9.]+) ms preparing' -and $line -notmatch ', \d{1,3} draws/frame') { [void]($line -match 'larp_gpu::host: ([0-9.]+) fps, [0-9.]+ ms/frame \(([0-9.]+) ms preparing'); [void]$fps.Add([double]::Parse($Matches[1],$inv)); [void]$prep.Add([double]::Parse($Matches[2],$inv))
            if ($line -match '(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)') { $at = [DateTime]::ParseExact($Matches[1],'yyyy-MM-ddTHH:mm:ss',$inv); $gap = ($at - $playAt).TotalSeconds; if ($gap -gt 0 -and $gap -le 30) { $playMinutes += $gap / 60 }; $playAt = $at }
        }
        elseif ($line -match 'hitch: .*gpu_wait_ms=([0-9.]+)') {
            $hitches++; [void]$gpuWait.Add([double]::Parse($Matches[1],$inv))
            # The part of the late frame that took longest is its cause (the engine logs each part in ms).
            $top = 'other'; $topMs = 5.0
            foreach ($k in $causeKeys) { if ($line -match (' ' + $k + '=([0-9.]+)')) { $v = [double]::Parse($Matches[1],$inv); if ($v -gt $topMs) { $top = $k; $topMs = $v } } }
            $causeCount[$top]++
            # Menus and loading draw next to nothing: their late frames are no stutter in the game.
            if ($line -notmatch ' draws=\d{1,3} ') { $playCount[$top]++ }
            if ($line -match 'dt_ms=([0-9.]+)') { $causeMs[$top] += [double]::Parse($Matches[1],$inv) }
        }
        elseif ($line -match 'translate_overlap_us=(\d+) .*uncovered_us=(\d+) queue_overlap_us=(\d+)') {
            # Nebula Engine 0.20: what the image really waited for in its slowest command list.
            $slowLists++; $slowWork += [double]$Matches[1]; $slowQueue += [double]$Matches[3]; $slowIdle += [math]::Max(0.0,[double]$Matches[2] - [double]$Matches[3])
        }
        elseif ($line -match 'config_fit=\w+ est_gb=([0-9.]+)') { $estGb = [double]::Parse($Matches[1],$inv) }
        elseif ($line -match 'card_mb=(\d+) budget_mb=(\d+)') { $c=[int]$Matches[1]; if ($c -gt $cardMb) { $cardMb=$c; $budgetMb=[int]$Matches[2] } }
        elseif ($line -match 'neural rendering: off for the rest of the run') { $nrDropped = $true }
        elseif ($line -match 'neural rendering: selected runtime') { $nrOn = $true }
        elseif ($line -match 'host ray tracing: LARP_RT=off') { $rtOff = $true }
        elseif ($line -match 'neural rendering: feature made .* model=(\d+x\d+)') { $nrModel = $Matches[1] }
        elseif ($line -match 'neural rendering: paused for (.+)$') { $nrPaused = $Matches[1].Trim() }
        elseif ($line -match 'neural rendering: resuming') { $nrPaused = '' }
        elseif ($line -match 'low Windows memory headroom.*avail_phys_mb=(\d+)') { $m=[int]$Matches[1]; if ($lowRamMb -eq 0 -or $m -lt $lowRamMb) { $lowRamMb = $m } }
        elseif ($line -match 'frame generation: on, (\d+) generated to each frame') { $g=[int]$Matches[1]; if ($g -gt $maxGenerated) { $maxGenerated = $g } }
    }
    if ($fps.Count -lt 3) { return $null }
    $median = { param($list) $s = @($list | Sort-Object); if ($s.Count -eq 0) { 0 } else { $s[[int][Math]::Floor($s.Count / 2)] } }
    $settled = @($fps | Select-Object -Skip ([Math]::Min(2,$fps.Count - 1)))
    $avg = ($settled | Measure-Object -Average).Average; $low = ($settled | Measure-Object -Minimum).Minimum
    $frameMs = 1000.0 / [Math]::Max(1.0,$avg); $prepMs = & $median $prep; $waitMs = & $median $gpuWait
    $tips = New-Object 'System.Collections.Generic.List[string]'; $verdict = 'équilibrée'
    if ($budgetMb -gt 0 -and $cardMb -ge 0.92 * $budgetMb) { $verdict = 'limitée par la mémoire de la carte'; [void]$tips.Add('VRAM presque pleine (' + $cardMb + ' / ' + $budgetMb + ' Mo) : bouton « Garde-fou » de Graphiques, ou textures un niveau en dessous.') }
    if ($waitMs -ge 10 -or ($prepMs -lt 0.35 * $frameMs -and $avg -lt 45)) {
        $verdict = 'limitée par la carte graphique'
        [void]$tips.Add('Le GPU est le frein : upscaler en Équilibré (le ray tracing reste en Matériel : le couper casse l''éclairage des intérieurs), Ray Reconstruction coupée, sortie à la taille de l''écran.')
    } elseif ($prepMs -ge 0.5 * $frameMs) {
        $verdict = 'limitée par le processeur'
        [void]$tips.Add('Le processeur est le frein : densités de foule et de trafic à 75 %, distance de dessin à 90 %, workers en Auto. Le ray tracing coûte peu ici.')
    }
    if ($hitches -ge 10) { [void]$tips.Add("$hitches saccades notées par Nebula Engine : laisse la préparation des pipelines en Équilibré et évite d'ouvrir d'autres programmes lourds pendant le jeu.") }
    if ($nrDropped) { [void]$tips.Insert(0,'DLSS 5 N''A PAS TOURNÉ : Nebula Engine l''a coupé pour toute la partie, « mémoire vidéo insuffisante ». Sur 8 Go, le modèle de DLSS 5 ne tient pas avec le jeu. Reviens à tes réglages d''avant ou utilise le profil Qualité.') }
    elseif ($nrOn -and $nrPaused) { [void]$tips.Insert(0,'DLSS 5 N''A PAS TOURNÉ : Nebula Engine l''a mis en pause (« ' + $nrPaused + ' ») sans le reprendre. ' + $(if ($nrPaused -match 'FG|MFG') { 'Coupe la Frame Generation et le MFG-Unlocker pour l''avoir (le profil « Essai DLSS 5 » le fait).' } else { 'Libère de la VRAM (textures 1 niveau en moins).' }) + ' Les FPS de cette partie sont sans DLSS 5.') }
    elseif ($nrOn) { [void]$tips.Insert(0,'DLSS 5 A TENU toute la partie' + $(if ($nrModel) { ' (modèle ' + $nrModel + ')' } else { '' }) + ' : ' + [Math]::Round($avg,1) + ' vraies images par seconde en moyenne. En dessous de 30, reviens au profil « Net + fluide ».') }
    if ($slowLists -ge 3) {
        $all = [math]::Max(1.0,$slowWork + $slowQueue + $slowIdle)
        $part = { param($v) [math]::Round(100 * $v / $all) }
        $most = [math]::Max($slowWork,[math]::Max($slowQueue,$slowIdle))
        $why = if ($most -eq $slowWork) { 'le travail lui-même est long : foule et trafic plus bas' } elseif ($most -eq $slowQueue) { 'le travail attendait un cœur libre : ferme les programmes lourds' } else { 'le jeu n''avait pas fini de donner son travail : ça vient de lui' }
        [void]$tips.Add(('{0} images ont attendu le processeur plus de 25 ms : {1} % de calcul, {2} % de file d''attente, {3} % à attendre le jeu. {4}.' -f $slowLists,(& $part $slowWork),(& $part $slowQueue),(& $part $slowIdle),($why.Substring(0,1).ToUpper() + $why.Substring(1))))
    }
    if ($rtOff) { [void]$tips.Insert(0,'RAY TRACING COUPÉ pendant cette partie : Nebula Engine prévient que ça casse l''éclairage des intérieurs (zones noires avec des points blancs, objets qui brillent, bloom). Bouton « Remettre le ray tracing » juste en dessous.') }
    if ($lowRamMb -gt 0) { [void]$tips.Add("Mémoire du PC presque pleine (il restait $lowRamMb Mo) : Nebula Engine a ralenti la préparation des pipelines. Ferme le navigateur, Discord et les autres programmes lourds avant de jouer.") }
    if ($maxGenerated -ge 3) { [void]$tips.Add("Frame Generation à $($maxGenerated + 1)× : la carte calcule $maxGenerated fausses images pour une vraie, ce qui lui prend du temps et fait baisser les vraies images. Sur RTX 40, 2× ou 3× donne un jeu plus réactif.") }
    $causes = New-Object 'System.Collections.Generic.List[object]'
    foreach ($k in @($causeCount.Keys)) { if ($causeCount[$k] -gt 0) { [void]$causes.Add([pscustomobject]@{ Key=$k; Count=[int]$causeCount[$k]; AvgMs=[Math]::Round($causeMs[$k] / $causeCount[$k]) }) } }
    $causes = @($causes | Sort-Object Count -Descending)
    $texture = ''
    try {
        $stdout = $log.FullName -replace '\.stderr\.log$','.stdout.log'
        if (Test-Path -LiteralPath $stdout) {
            foreach ($l in [IO.File]::ReadLines($stdout)) {
                if ($l -match 'options set: .*texture_detail=([^,;]+)') { $texture = $Matches[1].Trim() }
                elseif ($l -match 'menu: texture_detail .+ -> (.+?), at once') { $texture = ($Matches[1] -replace ' \(full\)','').Trim() }
            }
        }
    } catch { }
    if ($texture -eq 'default') { $texture = 'full' }
    $script:SessionHitchCauses = $causes
    return [pscustomobject]@{ When=$log.LastWriteTime; AvgFps=[Math]::Round($avg,1); HitchCauses=$causes; EstGb=$estGb; Texture=$texture; LowFps=[Math]::Round($low,1); PrepMs=[Math]::Round($prepMs,1); GpuWaitMs=[Math]::Round($waitMs,1); Hitches=$hitches; CardMb=$cardMb; BudgetMb=$budgetMb; Verdict=$verdict; Tips=$tips; NrDropped=$nrDropped; Generated=$maxGenerated; PlayMinutes=[Math]::Round($playMinutes,1); PlayCauses=$playCount }
}

# The monitor's own (preferred) mode from its EDID, next to the mode Windows uses now.
function Get-DisplayCheck {
    if ($null -ne $script:DisplayCheck) { return $script:DisplayCheck }
    $nativeW = 0; $nativeH = 0
    try {
        $m = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorListedSupportedSourceModes -ErrorAction Stop | Select-Object -First 1
        $p = $m.MonitorSourceModes[[int]$m.PreferredMonitorSourceModeIndex]; $nativeW = [int]$p.HorizontalActivePixels; $nativeH = [int]$p.VerticalActivePixels
    } catch { }
    $curW = 0; $curH = 0
    try { $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $curW = [int]$b.Width; $curH = [int]$b.Height } catch { }
    $script:DisplayCheck = [pscustomobject]@{ NativeW=$nativeW; NativeH=$nativeH; CurrentW=$curW; CurrentH=$curH; Wrong=($nativeW -gt 0 -and $curW -gt 0 -and ($curW -lt $nativeW -or $curH -lt $nativeH)) }
    return $script:DisplayCheck
}

function Get-FreeMemoryMb {
    try { return [int]((Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).FreePhysicalMemory / 1024) } catch { return -1 }
}

# Windows' reservable memory (RAM + page file). Measured on 2026-12-23: the game reserves about 19 GB in the city; with
# Roblox Studio open only 0.8 GB of 43.5 was left (« System memory is low » in game), where Windows can end the game.
$script:GameCommitMb = 20480
function Get-CommitText([int]$FreeMb,[int]$LimitMb,$Programs) {
    if ($FreeMb -lt 0 -or $FreeMb -ge $script:GameCommitMb) { return '' }
    $top = @($Programs | Where-Object { $_.Mb -ge 1024 } | Sort-Object Mb -Descending | Select-Object -First 3 | ForEach-Object { $(if ($_.Name -like 'RobloxStudio*') { 'Roblox Studio' } else { $_.Name }) + ' (' + [Math]::Round($_.Mb / 1024,1) + ' Go)' })
    $text = 'Mémoire de Windows trop juste : il reste ' + [Math]::Round($FreeMb / 1024,1) + ' Go réservables sur ' + [Math]::Round($LimitMb / 1024,1) + ', et le jeu en prend environ 19 en ville. Risque de saccades et de fermeture du jeu.'
    if ($top.Count -gt 0) { $text += ' Ce qui en prend le plus : ' + ($top -join ', ') + '.' }
    return $text
}
function Get-CommitIssue {
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $free = [int]($os.FreeVirtualMemory / 1024); $limit = [int]($os.TotalVirtualMemorySize / 1024)
        if ($free -ge $script:GameCommitMb) { return '' }
        $programs = @(Get-Process | Where-Object { $_.ProcessName -notin @('vodka','svchost','System','Memory Compression') } | Group-Object ProcessName | ForEach-Object { [pscustomobject]@{ Name=$_.Name; Mb=[int](($_.Group | Measure-Object PrivateMemorySize64 -Sum).Sum / 1MB) } })
        return (Get-CommitText $free $limit $programs)
    } catch { return '' }
}

function Get-LaunchPreflight([hashtable]$Ini) {
    $issues = New-Object 'System.Collections.Generic.List[string]'
    $get = { param($k) $v=[string]$Ini[$k]; if([string]::IsNullOrWhiteSpace($v)){'default'}else{$v.Trim().ToLowerInvariant()} }
    $up = & $get 'upscaler'; $fg = & $get 'frame_generation'; $gen = & $get 'frame_generator'
    if ((& $get 'neural_rendering') -eq 'on') {
        $nr = Get-NeuralRenderingState
        if (-not $nr.Ready) { [void]$issues.Add('DLSS 5 Neural Rendering est activé mais ne peut pas tourner : ' + $nr.Hint) }
        if ($up -in @('off','default')) { [void]$issues.Add('DLSS 5 Neural Rendering demande un upscaler (DLSS, FSR ou XeSS) : il restera éteint.') }
    }
    if ((& $get 'frame_warp') -eq 'on') {
        $fw = Get-FrameWarpState
        if (-not $fw.Ready) { [void]$issues.Add('Reflex 2 Frame Warp est activé mais ' + $fw.Hint) }
        if ($fg -notin @('off','default') -and $gen -in @('fsr','xess')) { [void]$issues.Add("Reflex 2 Frame Warp ne marche pas avec la Frame Generation $($gen.ToUpper()) : Nebula Engine le bloquera. Choisis la Frame Generation DLSS.") }
    }
    if ($fg -in @('3x','4x') -and -not $script:HardwareProfile.NativeMfg -and -not $script:Config.launch.useMfgUnlocker -and -not (Test-MfgAuto)) { [void]$issues.Add("Frame Generation $fg sans RTX 50 et sans MFG-Unlocker : le pilote la limitera à 2×.") }
    if ($fg -in @('4x','5x','6x') -and -not $script:HardwareProfile.NativeMfg) { [void]$issues.Add("Frame Generation $fg sur une carte sans génération multiple native : chaque fausse image coûte du temps à la carte, donc moins de vraies images et plus de latence. 2× ou 3× est plus fluide en vrai.") }
    $disp = Get-DisplayCheck
    if ($disp.Wrong) { [void]$issues.Add(('Windows affiche ton écran en {0}×{1} alors qu''il est fait pour {2}×{3} : le jeu sera étiré et flou. Paramètres Windows > Affichage > Résolution de l''écran.' -f $disp.CurrentW,$disp.CurrentH,$disp.NativeW,$disp.NativeH)) }
    foreach ($hog in @($script:CpuHogs)) { if ($hog) { [void]$issues.Add((Get-CpuHogText $hog) + '. Ferme-le avant de jouer.') } }
    $free = Get-FreeMemoryMb
    if ($free -ge 0 -and $free -lt 3072) { [void]$issues.Add("Il ne reste que $free Mo de mémoire libre sur le PC : ferme le navigateur, Discord et les programmes lourds, sinon Nebula Engine ralentit et le jeu saccade.") }
    $commit = Get-CommitIssue
    if ($commit) { [void]$issues.Add($commit) }
    foreach ($bad in @(Get-InvalidVodkaSettings | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })) { [void]$issues.Add('Valeur que Nebula Engine ignorerait (Nebula la convertit au lancement) : ' + $bad) }
    return $issues
}

# Whether the engine 0.7.6 can run DLSS 5 Neural Rendering here, and why not.
function Get-NeuralRenderingState {
    $hw = $script:HardwareProfile
    $version = [version]'0.0.0'; [void][version]::TryParse([string]$script:VodkaVersion,[ref]$version)
    $driver = Get-NvidiaDriverNumber ([string]$hw.DriverVersion)
    $signed = Join-Path $script:CoreRoot 'dlss\nvngx_dlssnr.dll'; $compat = Join-Path $script:CoreRoot 'dlss-nr-compat\nvngx_dlssnr.dll'
    $about = 'Expérimental : réseau neuronal NVIDIA appliqué à l''image finie. Demande un upscaler actif. Coûte des FPS et de la VRAM : sur une carte de 8 Go, à essayer avec la résolution neuronale à 75 % ou 50 %.'
    if (-not $hw.IsNvidiaRtx) { return [pscustomobject]@{ Ready=$false; Hint='Indisponible : DLSS 5 Neural Rendering demande une NVIDIA RTX.' } }
    if ($hw.IsRtx50) {
        if (Test-Path -LiteralPath $signed) { return [pscustomobject]@{ Ready=$true; Hint=$about } }
        return [pscustomobject]@{ Ready=$false; Hint='RTX 50 : il manque dlss\nvngx_dlssnr.dll (signé NVIDIA) : bouton ci-dessous, empreinte vérifiée.' }
    }
    if ($version -lt [version]'0.7.3') { return [pscustomobject]@{ Ready=$false; Hint='Sur RTX 20/30/40, il faut Nebula Engine Beta.' } }
    if ($driver -gt 0 -and $driver -lt 610.88) { return [pscustomobject]@{ Ready=$false; Hint=(('Pilote NVIDIA {0:0.00} : ' + $script:EngineName + ' ' + $script:VodkaVersion + ' demande 610.88 ou plus récent pour les RTX 20/30/40.') -f $driver) } }
    if (Test-Path -LiteralPath $compat) { return [pscustomobject]@{ Ready=$true; Hint=('RTX 20/30/40 via le chargeur openNR de ' + $script:EngineName + ' ' + $script:VodkaVersion + ' (empreinte fixée par Nebula Engine). ' + $about) } }
    return [pscustomobject]@{ Ready=$false; Hint='Ta carte et ton pilote sont compatibles (' + $script:EngineName + ' ' + $script:VodkaVersion + '). Il manque dlss-nr-compat\nvngx_dlssnr.dll : bouton ci-dessous (archive de 711 Mo, empreintes fixées par Nebula Engine vérifiées).' }
}

# The output size sent to the engine. With Ultrawide on, never more than the screen: the engine still set the title to a saved
# 4K on a 1440p screen (logs: "resolution 3840x2160 from LARP_RESOLUTION"), which cost GPU time and showed nothing more.
function Get-LaunchResolution($Launch) {
    $res = [string]$Launch.resolution
    $hw = $script:HardwareProfile
    if ([string]::IsNullOrWhiteSpace($res) -or $res -eq 'default') {
        # 1.19.0: « Auto » is the screen's size. Sending nothing let the title fall back to its own 1920x1080
        # while the launcher showed 2560x1440 (log of 21/12/2026: output 1920x1080, render 1280x720).
        if ($null -ne $hw -and [int]$hw.DisplayWidth -ge 1280 -and [int]$hw.DisplayHeight -ge 720) { return ('{0}x{1}' -f [int]$hw.DisplayWidth,[int]$hw.DisplayHeight) }
        return $null
    }
    if ($Launch.ultrawide -and $null -ne $hw -and [int]$hw.DisplayWidth -gt 0 -and $res -match '^(\d+)x(\d+)$') {
        if ([int]$Matches[1] -gt [int]$hw.DisplayWidth -or [int]$Matches[2] -gt [int]$hw.DisplayHeight) { return ('{0}x{1}' -f [int]$hw.DisplayWidth,[int]$hw.DisplayHeight) }
    }
    return $res
}

# Starts vodka.exe with no console window and copies its two streams into the log files, as the old redirect did.
function Start-HiddenCore([string]$FilePath,[string]$Arguments,[string]$WorkingDirectory,[string]$OutLog,[string]$ErrLog) {
    if (-not ('NebulaHiddenProcess' -as [type])) {
        Add-Type -TypeDefinition @"
using System; using System.Diagnostics; using System.IO;
public static class NebulaHiddenProcess {
    static void Pump(Stream source, string path) {
        var output = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete);
        source.CopyToAsync(output).ContinueWith(t => { output.Dispose(); });
    }
    public static Process Start(string file, string arguments, string directory, string outLog, string errLog) {
        var info = new ProcessStartInfo(file, arguments);
        info.WorkingDirectory = directory; info.UseShellExecute = false; info.CreateNoWindow = true;
        info.RedirectStandardOutput = true; info.RedirectStandardError = true;
        var process = Process.Start(info);
        Pump(process.StandardOutput.BaseStream, outLog);
        Pump(process.StandardError.BaseStream, errLog);
        return process;
    }
}
"@
    }
    return [NebulaHiddenProcess]::Start($FilePath,$Arguments,$WorkingDirectory,$OutLog,$ErrLog)
}

# Nebula telemetry capsule. The game log supplies rendered FPS and, when frame generation
# is active, the present multiplier; the UI labels both values instead of conflating them.
function Start-FpsCounter($Process,[string]$ErrLog) {
    if (-not ('NebulaClickThrough' -as [type])) {
        Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class NebulaClickThrough {
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
    public static void Apply(IntPtr h) { SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x20 | 0x80 | 0x80000 | 0x08000000); }
}
"@
    }
    if ($null -ne $script:FpsCounter) { try { $script:FpsCounter.Timer.Stop(); $script:FpsCounter.Window.Close() } catch { } }
    $w = New-Object System.Windows.Window
    $w.WindowStyle = 'None'; $w.AllowsTransparency = $true; $w.Background = [System.Windows.Media.Brushes]::Transparent
    $w.Topmost = $true; $w.ShowInTaskbar = $false; $w.ShowActivated = $false; $w.Focusable = $false; $w.SizeToContent = 'WidthAndHeight'; $w.IsHitTestVisible = $false
    $border = New-Object System.Windows.Controls.Border
    $border.CornerRadius = [System.Windows.CornerRadius]::new(18); $border.Padding = [System.Windows.Thickness]::new(14,10,16,11)
    $gradient = New-Object System.Windows.Media.LinearGradientBrush
    $gradient.StartPoint = [System.Windows.Point]::new(0,0); $gradient.EndPoint = [System.Windows.Point]::new(1,1)
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(238,20,13,39),0))
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(242,42,25,72),1))
    $border.Background = $gradient
    $border.BorderBrush = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(230,155,104,255)); $border.BorderThickness = [System.Windows.Thickness]::new(1)
    $stack = New-Object System.Windows.Controls.StackPanel
    $brandRow = New-Object System.Windows.Controls.StackPanel; $brandRow.Orientation = 'Horizontal'
    $mark = New-Object System.Windows.Controls.Border; $mark.Width = 22; $mark.Height = 22; $mark.CornerRadius = [System.Windows.CornerRadius]::new(11)
    $mark.Background = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(155,104,255))
    $markText = New-Object System.Windows.Controls.TextBlock; $markText.Text = 'N'; $markText.HorizontalAlignment = 'Center'; $markText.VerticalAlignment = 'Center'; $markText.FontSize = 13; $markText.FontWeight = 'Bold'; $markText.Foreground = [System.Windows.Media.Brushes]::White
    $mark.Child = $markText; [void]$brandRow.Children.Add($mark)
    $brand = New-Object System.Windows.Controls.TextBlock; $brand.Text = 'ZENIX  /  LIVE'; $brand.Margin = [System.Windows.Thickness]::new(8,3,0,0); $brand.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI'); $brand.FontSize = 10; $brand.FontWeight = 'SemiBold'; $brand.Foreground = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(208,198,237)); [void]$brandRow.Children.Add($brand)
    [void]$stack.Children.Add($brandRow)
    $text = New-Object System.Windows.Controls.TextBlock
    $text.Text = '--'; $text.Margin = [System.Windows.Thickness]::new(1,1,0,-1); $text.FontFamily = [System.Windows.Media.FontFamily]::new('Bahnschrift, Segoe UI'); $text.FontSize = 30; $text.FontWeight = 'Bold'
    $text.Foreground = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(248,245,255)); [void]$stack.Children.Add($text)
    $detail = New-Object System.Windows.Controls.TextBlock
    $detail.Text = 'FPS AFFICHÉS  ·  RENDU —'; $detail.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI'); $detail.FontSize = 9; $detail.FontWeight = 'SemiBold'
    $detail.Foreground = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(150,135,187)); [void]$stack.Children.Add($detail)
    $border.Child = $stack; $w.Content = $border
    $area = [System.Windows.SystemParameters]::WorkArea
    $w.Left = $area.Right - 206; $w.Top = $area.Top + 18
    $w.Add_SourceInitialized({ param($sender,$e) [NebulaClickThrough]::Apply((New-Object System.Windows.Interop.WindowInteropHelper($sender)).Handle) })
    $state = [pscustomobject]@{ Window=$w; Text=$text; Detail=$detail; Process=$Process; Log=$ErrLog; Offset=[long]0; Rest=''; Real=0.0; Each=1; EachAt=[datetime]::MinValue; Timer=$null }
    $timer = New-Object System.Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromSeconds(1); $state.Timer = $timer
    $script:FpsCounter = $state
    $timer.Add_Tick({
        $s = $script:FpsCounter
        if ($null -eq $s) { return }
        try {
            if ($s.Process.HasExited) { $s.Timer.Stop(); $s.Window.Close(); $script:FpsCounter = $null; return }
            if (-not (Test-Path -LiteralPath $s.Log)) { return }
            $fs = [System.IO.FileStream]::new($s.Log,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]'ReadWrite, Delete')
            try {
                if ($fs.Length -lt $s.Offset) { $s.Offset = 0; $s.Rest = '' }
                $fs.Seek($s.Offset,[System.IO.SeekOrigin]::Begin) | Out-Null
                $buffer = New-Object byte[] ([int][Math]::Min(4MB,$fs.Length - $s.Offset))
                $read = $fs.Read($buffer,0,$buffer.Length); $s.Offset += $read
            } finally { $fs.Dispose() }
            if ($read -le 0) { return }
            $chunk = $s.Rest + [System.Text.Encoding]::UTF8.GetString($buffer,0,$read)
            $cut = $chunk.LastIndexOf("`n")
            if ($cut -lt 0) { $s.Rest = $chunk; return }
            $s.Rest = $chunk.Substring($cut + 1)
            foreach ($line in $chunk.Substring(0,$cut).Split("`n")) {
                if ($line -match 'larp_gpu::host: (\d+(?:\.\d+)?) fps, ') { $s.Real = [double]::Parse($Matches[1],[Globalization.CultureInfo]::InvariantCulture) }
                elseif ($line -match 'larp_gpu::dlssfg: .*presented_each=(\d+)') { $s.Each = [Math]::Max(1,[int]$Matches[1]); $s.EachAt = Get-Date }
                elseif ($line -match 'larp_gpu::dlssfg: .*(paused for frame|switched off)') { $s.Each = 1 }
            }
            if ($s.Real -le 0) { return }
            $each = if (((Get-Date) - $s.EachAt).TotalSeconds -le 25) { $s.Each } else { 1 }
            $shown = [int][Math]::Round($s.Real * $each)
            $s.Text.Text = [string]$shown
            $s.Detail.Text = ('FPS AFFICHÉS  ·  RENDU {0:N0}' -f $s.Real)
            $s.Text.Foreground = [System.Windows.Media.SolidColorBrush]::new($(if ($shown -ge 60) { [System.Windows.Media.Color]::FromRgb(82,230,208) } elseif ($shown -ge 30) { [System.Windows.Media.Color]::FromRgb(255,195,110) } else { [System.Windows.Media.Color]::FromRgb(255,110,145) }))
        } catch { }
    })
    $w.Show()
    $timer.Start()
}

$script:HwMon = $null


function Update-LauncherState {
    $w = $script:Window
    if ($null -eq $w -or $w.WindowState -eq [System.Windows.WindowState]::Minimized) { return }
    $running = @(Get-GameProcess | Where-Object { $_.ProcessName -ne 'vodka-launcher' }).Count -gt 0
    try { Set-NebulaCardUse $running } catch { }
    $state = if ($running) { 'jeu en cours' } elseif (-not (Test-EnginePresent)) { 'à choisir avant de jouer' } else { 'prêt à jouer' }
    $w.FindName('HeaderState').Text = '' + $script:EngineName + ' ' + $script:VodkaVersion + '  ·  ' + $state
    $w.FindName('SideState').Text = $(if ($running) { 'Jeu en cours' } else { 'Jeu fermé' })
}

function Initialize-LauncherState {
    $w = $script:Window
    $hw = $script:HardwareProfile
    $facts = New-Object System.Collections.Generic.List[string]
    $facts.Add('' + $script:EngineName + ' ' + $script:VodkaVersion)
    if ($script:LightUi) { $facts.Add('MODE LÉGER (' + $script:LightUiReason + ')') }
    try {
        $zen = Join-Path $script:ModsRoot 'Zenix.asi'
        if (Test-Path -LiteralPath $zen) { $facts.Add('ZENIX ' + (Get-ZenixAsiVersion $zen)) } else { $facts.Add('ZENIX NON INSTALLÉ') }
    } catch { }
    if ($hw.GpuName) { $facts.Add(([string]$hw.GpuName).Replace('NVIDIA GeForce ','').ToUpper() + $(if ([int]$hw.VramGb -gt 0) { ' ' + [int]$hw.VramGb + ' GO' } else { '' })) }
    try {
        $saves = @(Get-ChildItem -LiteralPath $script:SaveRoot -File -Recurse -ErrorAction Stop)
        if ($saves.Count -gt 0) { $facts.Add($saves.Count.ToString() + ' FICHIERS DE SAUVEGARDE, DERNIER ' + ($saves | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime.ToString('dd/MM HH:mm')) }
    } catch { }
    $w.FindName('FooterFacts').Text = (($facts | ForEach-Object { ConvertTo-UiCase $_ }) -join '   ·   ')
    Update-LauncherState
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(5)
    $timer.Add_Tick({ try { Update-LauncherState } catch { } })
    $timer.Start()
    $script:LauncherStateTimer = $timer
}

function Initialize-Parallax {
    if ($script:LightUi) { return }
    $w = $script:Window
    $art = $w.FindName('HeroArt'); $glow = $w.FindName('HoloGlow')
    if ($null -eq $art) { return }
    $group = New-Object System.Windows.Media.TransformGroup
    $scale = New-Object System.Windows.Media.ScaleTransform(1.06,1.06)
    $script:ArtShift = New-Object System.Windows.Media.TranslateTransform
    [void]$group.Children.Add($scale); [void]$group.Children.Add($script:ArtShift)
    $art.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
    $art.RenderTransform = $group
    $script:GlowShift = New-Object System.Windows.Media.TranslateTransform
    if ($null -ne $glow) { $glow.RenderTransform = $script:GlowShift }
    $script:ParallaxLast = [System.Windows.Point]::new(0,0)
    $w.Add_MouseMove({
        param($s,$e)
        $p = $e.GetPosition($script:Window)
        $ww = [Math]::Max(1.0,$script:Window.ActualWidth); $wh = [Math]::Max(1.0,$script:Window.ActualHeight)
        $nx = ($p.X / $ww) * 2 - 1; $ny = ($p.Y / $wh) * 2 - 1
        if ([Math]::Abs($nx - $script:ParallaxLast.X) -lt 0.01 -and [Math]::Abs($ny - $script:ParallaxLast.Y) -lt 0.01) { return }
        $script:ParallaxLast = [System.Windows.Point]::new($nx,$ny)
        $script:ArtShift.X = -$nx * 18; $script:ArtShift.Y = -$ny * 10
        $script:GlowShift.X = $nx * 26; $script:GlowShift.Y = $ny * 14
        if ($null -ne $script:BannerShift -and $script:CurrentPage -eq 'home') { $script:BannerShift.X = -$nx * 22; $script:BannerShift.Y = -$ny * 12; if ($null -ne $script:PlanetShift) { $script:PlanetShift.X = $nx * 16; $script:PlanetShift.Y = $ny * 10 } }
    })
}

function Stop-HwMonitor {
    $m = $script:HwMon
    $script:HwMon = $null
    if ($null -eq $m) { return }
    try { $m.Timer.Stop() } catch { }
    if ($null -ne $m.Smi) { try { if (-not $m.Smi.HasExited) { $m.Smi.Kill() } } catch { }; try { $m.Smi.Dispose() } catch { } }
    foreach ($c in @($m.Cpu,$m.Mem)) { if ($null -ne $c) { try { $c.Dispose() } catch { } } }
}

function Get-LiveGameFps {
    $log = Get-ChildItem -LiteralPath $script:LogPath -Filter 'vodka-*.stderr.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -eq $log -or ((Get-Date) - $log.LastWriteTime).TotalSeconds -gt 20) { return $null }
    $fs = $null
    try {
        $fs = [IO.FileStream]::new($log.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        $len = [Math]::Min([long]16384,$fs.Length); [void]$fs.Seek(-$len,[IO.SeekOrigin]::End)
        $buf = New-Object byte[] $len; [void]$fs.Read($buf,0,$len)
        $tail = [Text.Encoding]::UTF8.GetString($buf)
        $ms = [regex]::Matches($tail,'host: ([0-9.]+) fps')
        if ($ms.Count -gt 0) { return [double]::Parse($ms[$ms.Count - 1].Groups[1].Value,[Globalization.CultureInfo]::InvariantCulture) }
    } catch { } finally { if ($null -ne $fs) { $fs.Dispose() } }
    return $null
}

function Start-HwMonitor($Label) {
    Stop-HwMonitor
    $m = [pscustomobject]@{ Label=$Label; Timer=$null; Smi=$null; Read=$null; Gpu=''; Cpu=$null; Mem=$null; TotalMb=0; Errors=0 }
    try { $m.Cpu = New-Object System.Diagnostics.PerformanceCounter('Processor','% Processor Time','_Total'); [void]$m.Cpu.NextValue() } catch { $m.Cpu = $null }
    try { $m.Mem = New-Object System.Diagnostics.PerformanceCounter('Memory','Available MBytes') } catch { $m.Mem = $null }
    try { $m.TotalMb = [int]((Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1MB) } catch { }
    $smi = Join-Path $env:WINDIR 'System32\nvidia-smi.exe'
    if ($script:HardwareProfile.IsNvidiaRtx -and (Test-Path -LiteralPath $smi)) {
        try {
            $psi = New-Object System.Diagnostics.ProcessStartInfo($smi,'--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw,clocks.gr --format=csv,noheader,nounits -lms 2000')
            $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.CreateNoWindow = $true
            $m.Smi = [System.Diagnostics.Process]::Start($psi)
            $m.Read = $m.Smi.StandardOutput.ReadLineAsync()
        } catch { $m.Smi = $null; Write-NebulaLog ('Moniteur : nvidia-smi non lancé : ' + $_.Exception.Message) }
    }
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $m.Timer = $timer
    $script:HwMon = $m
    $timer.Add_Tick({
        $m = $script:HwMon
        if ($null -eq $m) { return }
        try {
            if ($script:CurrentPage -ne 'tools' -or $script:Window.WindowState -eq [System.Windows.WindowState]::Minimized) { Stop-HwMonitor; return }
            # Take every line nvidia-smi printed since the last tick; keep the newest.
            while ($null -ne $m.Read -and $m.Read.IsCompleted) {
                $line = $m.Read.Result
                if ($null -eq $line) { $m.Read = $null; break }
                $m.Gpu = $line
                $m.Read = $m.Smi.StandardOutput.ReadLineAsync()
            }
            $rows = New-Object System.Collections.Generic.List[string]
            if ($null -ne $m.Cpu) { $rows.Add('PROCESSEUR  ' + [int]$m.Cpu.NextValue() + ' %') } else { $rows.Add('PROCESSEUR  non disponible (compteur Windows absent)') }
            if ($null -ne $m.Mem -and $m.TotalMb -gt 0) { $free = [int]$m.Mem.NextValue(); $rows.Add('RAM  ' + [Math]::Round(($m.TotalMb - $free) / 1024,1) + ' / ' + [Math]::Round($m.TotalMb / 1024,1) + ' Go') }
            $g = @($m.Gpu -split ',' | ForEach-Object { $_.Trim() })
            if ($g.Count -ge 6) {
                $power = if ($g[4] -match '^[0-9.]+$') { ' • ' + [int][double]::Parse($g[4],[Globalization.CultureInfo]::InvariantCulture) + ' W' } else { '' }
                $rows.Add('CARTE GRAPHIQUE  ' + $g[0] + ' % • ' + $g[1] + ' °C • ' + $g[5] + ' MHz' + $power)
                $rows.Add('VRAM  ' + [Math]::Round([double]$g[2] / 1024,2) + ' / ' + [Math]::Round([double]$g[3] / 1024,1) + ' Go')
            } elseif ($null -eq $m.Smi) { $rows.Add('CARTE GRAPHIQUE  non disponible (nvidia-smi absent ou carte non NVIDIA)') }
            else { $rows.Add('CARTE GRAPHIQUE  lecture en cours…') }
            $rows.Add('TEMPÉRATURE PROCESSEUR  non disponible : Windows ne la donne pas sans pilote du fabricant')
            $game = @(Get-GameProcess)
            if ($game.Count -gt 0) {
                $fps = Get-LiveGameFps
                $rows.Add('JEU  en cours (' + (($game | ForEach-Object { $_.ProcessName }) -join ', ') + ')' + $(if ($null -ne $fps) { ' • ' + $fps + ' vraies images/s' } else { '' }))
            } else { $rows.Add('JEU  fermé') }
            $me = [System.Diagnostics.Process]::GetCurrentProcess()
            $rows.Add('NEBULA  ' + [int]($me.PrivateMemorySize64 / 1MB) + ' Mo de RAM')
            $me.Dispose()
            $m.Label.Text = ($rows -join [Environment]::NewLine)
        } catch {
            $m.Errors++
            Write-NebulaLog ('Moniteur : ' + $_.Exception.Message)
            if ($m.Errors -ge 3) { $m.Label.Text = 'Moniteur arrêté après 3 erreurs (détails dans nebula.log).'; Stop-HwMonitor }
        }
    })
    $timer.Start()
}

function Get-GameProcess {
    @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^(vodka|tequila|larp|larp-znver5|game_scarlett_master|gta6)$' })
}

$script:UiThemePath = Join-Path $script:AppDataPath 'ui-theme.txt'
$script:UiTheme = 'hologramme'
try { if (Test-Path -LiteralPath $script:UiThemePath) { $savedTheme = ([IO.File]::ReadAllText($script:UiThemePath)).Trim(); if ($savedTheme -in @('ember','hologramme')) { $script:UiTheme = $savedTheme } } } catch { }
$script:ThemeCache = @{}

# Ember palette, from the engine 0.7.6 launcher/src/theme.css ("ember"): warm neutrals (hue 30) and accent #F97316.
# Status colours (green, yellow, red) keep their meaning and are not changed.
function Convert-ThemeColor([string]$Color) {
    if ($script:UiTheme -ne 'ember' -or [string]::IsNullOrWhiteSpace($Color) -or $Color[0] -ne '#') { return $Color }
    if ($script:ThemeCache.ContainsKey($Color)) { return $script:ThemeCache[$Color] }
    $hex = $Color.Substring(1)
    if ($hex.Length -eq 6) { $alpha = 'FF' } elseif ($hex.Length -eq 8) { $alpha = $hex.Substring(0,2); $hex = $hex.Substring(2) } else { return $Color }
    $r = [Convert]::ToInt32($hex.Substring(0,2),16) / 255.0; $g = [Convert]::ToInt32($hex.Substring(2,2),16) / 255.0; $b = [Convert]::ToInt32($hex.Substring(4,2),16) / 255.0
    $max = [Math]::Max($r,[Math]::Max($g,$b)); $min = [Math]::Min($r,[Math]::Min($g,$b)); $l = ($max + $min) / 2; $d = $max - $min
    $h = 0.0; $s = 0.0
    if ($d -gt 0.0001) {
        $s = if ($l -gt 0.5) { $d / (2 - $max - $min) } else { $d / ($max + $min) }
        if ($max -eq $r) { $h = (($g - $b) / $d) % 6 } elseif ($max -eq $g) { $h = ($b - $r) / $d + 2 } else { $h = ($r - $g) / $d + 4 }
        $h = $h * 60; if ($h -lt 0) { $h += 360 }
    }
    $status = ($s -ge 0.35) -and ($h -lt 35 -or $h -ge 345 -or ($h -ge 35 -and $h -lt 160))
    if ($status -and $l -ge 0.32) { $script:ThemeCache[$Color] = $Color; return $Color }
    if ($l -lt 0.32 -or $l -ge 0.78 -or $s -lt 0.35) { $nh = 30.0; $ns = [Math]::Min($s,0.10) + 0.04 }   # structure and text: warm neutral
    else { $nh = 25.0; $ns = [Math]::Max(0.80,[Math]::Min(0.95,$s)) }                                   # accent: VODKA orange
    $c = (1 - [Math]::Abs(2 * $l - 1)) * $ns; $x = $c * (1 - [Math]::Abs((($nh / 60) % 2) - 1)); $m = $l - $c / 2
    $rgb = if ($nh -lt 60) { @($c,$x,0) } else { @($x,$c,0) }
    $out = '#' + $alpha + (($rgb | ForEach-Object { '{0:X2}' -f [int][Math]::Round([Math]::Max(0.0,[Math]::Min(1.0,[double]$_ + $m)) * 255.0) }) -join '')
    $script:ThemeCache[$Color] = $out
    return $out
}
function ThemeColor([int[]]$Argb) {
    $c = if ($Argb.Count -eq 4) { [System.Windows.Media.Color]::FromArgb($Argb[0],$Argb[1],$Argb[2],$Argb[3]) } else { [System.Windows.Media.Color]::FromRgb($Argb[0],$Argb[1],$Argb[2]) }
    if ($script:UiTheme -eq 'hologramme') { return [System.Windows.Media.Color]([System.Windows.Media.ColorConverter]::ConvertFromString((Convert-NebulaAccent $c.ToString()))) }
    if ($script:UiTheme -ne 'ember') { return $c }
    return [System.Windows.Media.Color]([System.Windows.Media.ColorConverter]::ConvertFromString((Convert-ThemeColor $c.ToString())))
}
function Convert-NebulaAccent([string]$Color) {
    if ($script:UiTheme -ne 'hologramme' -or [string]::IsNullOrWhiteSpace($Color) -or $Color[0] -ne '#') { return $Color }
    $hex = $Color.Substring(1)
    if ($hex.Length -eq 8) { $alpha = $hex.Substring(0,2); $hex = $hex.Substring(2) } elseif ($hex.Length -eq 6) { $alpha = '' } else { return $Color }
    $r = [Convert]::ToInt32($hex.Substring(0,2),16) / 255.0; $g = [Convert]::ToInt32($hex.Substring(2,2),16) / 255.0; $b = [Convert]::ToInt32($hex.Substring(4,2),16) / 255.0
    $max = [Math]::Max($r,[Math]::Max($g,$b)); $min = [Math]::Min($r,[Math]::Min($g,$b)); $l = ($max + $min) / 2; $d = $max - $min
    if ($d -lt 0.0001) { return $Color }
    $s = if ($l -gt 0.5) { $d / (2 - $max - $min) } else { $d / ($max + $min) }
    if ($max -eq $r) { $h = (($g - $b) / $d) % 6 } elseif ($max -eq $g) { $h = ($b - $r) / $d + 2 } else { $h = ($r - $g) / $d + 4 }
    $h *= 60; if ($h -lt 0) { $h += 360 }
    # Keep status colors and warm neutrals intact. Re-map cyan/blue UI accents into Nebula violet.
    if ($h -lt 165 -or $h -gt 235) { return $Color }
    if ($s -lt 0.45 -and $l -ge 0.32) { $s = $s * 0.35 } elseif ($l -lt 0.32) { $s = $s * 0.4 } else { $s = [Math]::Min($s,0.92); if ($l -ge 0.45 -and $l -lt 0.70) { $l = 0.70 } }
    $nh = 256.0; $c = (1 - [Math]::Abs(2 * $l - 1)) * $s; $x = $c * (1 - [Math]::Abs((($nh / 60) % 2) - 1)); $m = $l - $c / 2
    if ($nh -lt 300) { $rgb = @($x,0,$c) } else { $rgb = @($c,0,$x) }
    return '#' + $alpha + (($rgb | ForEach-Object { '{0:X2}' -f [int][Math]::Round(([double]$_ + $m) * 255) }) -join '')
}
function Convert-ThemeXaml([string]$Xaml) {
    if ($script:UiTheme -eq 'hologramme') { return [regex]::Replace($Xaml,'#(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6})\b',{ param($m) Convert-NebulaAccent $m.Value.ToUpperInvariant() }) }
    if ($script:UiTheme -ne 'ember') { return $Xaml }
    $Xaml = [regex]::Replace($Xaml,'#(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6})\b',{ param($m) Convert-ThemeColor $m.Value.ToUpperInvariant() })
    $Xaml = $Xaml.Replace('CornerRadius="2,12,2,12"','CornerRadius="8"').Replace('CornerRadius="2,8,2,8"','CornerRadius="6"')
    $Xaml = [regex]::Replace($Xaml,'(<DropShadowEffect[^>]*?Opacity=")([0-9.]+)(")',{ param($m) $m.Groups[1].Value + ([double]::Parse($m.Groups[2].Value,[Globalization.CultureInfo]::InvariantCulture) * 0.3).ToString('0.##',[Globalization.CultureInfo]::InvariantCulture) + $m.Groups[3].Value })
    return $Xaml.Replace('FontFamily="Bahnschrift"','FontFamily="Segoe UI Variable Display, Segoe UI"')
}
# Main window in Ember: only the accent and background colours are swapped (a full conversion of this window
# left white patches over the background picture in WPF; pages and controls are converted by Convert-ThemeXaml).
function Convert-MainWindowXaml([string]$Xaml) {
    if ($script:UiTheme -eq 'hologramme') { return [regex]::Replace($Xaml,'#(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6})\b',{ param($m) Convert-NebulaAccent $m.Value.ToUpperInvariant() }) }
    if ($script:UiTheme -ne 'ember') { return $Xaml }
    foreach ($pair in @(@('39F0FF','F97316'),@('8B6CFF','EA580C'),@('8CF6FF','FDBA74'),@('5FD9EA','FB923C'),@('7FCFDD','FB923C'),@('4FA9BA','C2410C'),@('E6FBFF','F5F2EE'),@('F3FDFF','F5F2EE'),@('03050B','0C0B0A'),@('03060D','0C0B0A'),@('061424','141210'),@('110A26','1C1917'),@('03070F','0C0B0A'),@('10082A','141210'),@('102A3A','1C1917'),@('1B2230','1C1917'),@('344158','433B35'),@('382735','2A1D18'),@('604456','5A3A2A'))) {
        $Xaml = $Xaml.Replace($pair[0],$pair[1])
    }
    return $Xaml.Replace('CornerRadius="2,8,2,8"','CornerRadius="6"')
}function Set-UiTheme([string]$Theme) {
    New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
    [IO.File]::WriteAllText($script:UiThemePath,$Theme,$script:Utf8NoBom)
    [void][System.Windows.MessageBox]::Show(('Thème « ' + $(if ($Theme -eq 'ember') { 'Ember sobre' } else { 'Nebula Violet • Planète' }) + ' » enregistré. Il s''affiche au prochain démarrage de Nebula.'),'Nebula Launcher','OK','Information')
}

$script:ColorMap = @{
    '#101B2A'='#17111C'; '#111B2A'='#1A1420'; '#111E2B'='#1C1421'; '#0A1421'='#15101C'; '#0A1420'='#15101C'; '#0A1320'='#15101C'; '#0B1421'='#17111D'; '#0B1420'='#17111D'; '#142031'='#201824'; '#142338'='#241427'; '#14283A'='#2A1728'; '#101827'='#17101C'; '#101A28'='#17101C'; '#10243C'='#211227'; '#0C1A2A'='#17101D'; '#0B1B2A'='#160B1B'; '#080F1A'='#0C0810'; '#07101C'='#0B0711'; '#07101A'='#0B0711'; '#0D1725'='#170D1C'; '#131326'='#271122'; '#1A2030'='#211725'; '#172A3B'='#29192D'; '#1D5362'='#A62D64'; '#26384B'='#423149'; '#263A4D'='#423149'; '#2B3C4F'='#423149'; '#34485C'='#503A54'; '#2A3A4B'='#49354D'; '#1D2D3E'='#3D2A42'; '#2C4054'='#493249'; '#17283A'='#3A2439'; '#1B2B3C'='#3C263B'; '#3A938B'='#D84890'; '#397D7A'='#D84890'; '#3C9C91'='#F55DA4'; '#17484A'='#702343'; '#193943'='#54213E'; '#154445'='#48203A'; '#161E2B'='#241523'; '#503141'='#6E3150'; '#2A1D2A'='#3B1A2A'; '#483454'='#572A51'; '#743A67'='#8E3974'; '#326F83'='#6A3167'; '#00743A'='#8E3974';
    '#58DCC8'='#FF65A8'; '#60DFCE'='#FF73B7'; '#8AF0DE'='#FFABD0'; '#7BE6D6'='#FF8FC4'; '#68E8D6'='#FF5FA2'; '#69D8D0'='#FF5FA2'; '#68DCD0'='#FF6AAE'; '#56D6D0'='#FF61A7'; '#79EFDC'='#FFB3D2'; '#79C1B5'='#FB7FB4'; '#8BD7D0'='#FFB4D3'; '#74AAA9'='#B06D8F'; '#42D5C2'='#FF5FA2'; '#84D9C9'='#FF85BE'; '#6EDBCB'='#FF7AB6'; '#6FE0C8'='#FF82BA'; '#75DACA'='#FF99C7'; '#87DCCD'='#FF91C4'; '#61DCC9'='#FF7EB8'; '#7C91A6'='#B7A5B6'; '#62778D'='#A08FA5'; '#61758A'='#A08FA5'; '#73869A'='#A998A8'; '#8294A7'='#A998A8'; '#8596A8'='#A998A8'; '#899BAD'='#AE9BAE'; '#91A5B8'='#B6A5B5'; '#95A6B8'='#B7A7B7'; '#A6B7C7'='#C0AFC0'; '#A8B7C6'='#BDAEBC'; '#A8B7C7'='#BDAEBC'; '#A9B8C6'='#C2B2C1'; '#AAB8C6'='#C2B2C1'; '#AFC2D2'='#CDBBCC'; '#B6C5D2'='#D1C0CF'; '#B8C8D6'='#D0BFCE'; '#B9C9D6'='#D1C2D0'; '#BBC8D6'='#D0C0CE'; '#C0CCD8'='#DDCAD8'; '#C1CEDA'='#DDCAD8'; '#C5D0DC'='#DDCDD9'; '#D1A889'='#E7A8BF'; '#D5E0EA'='#E7DDE6'; '#D7E2EC'='#F0E5EF'; '#E1E9F1'='#F6EDF5'; '#E1EAF2'='#F6EDF5'; '#E4FFF8'='#FFF2FA'; '#E5EDF5'='#F7F1F6'; '#E7EDF5'='#F7F1F6'; '#E8F0F7'='#F4ECF3'; '#EDF4FA'='#F7EFF6'; '#EEF4FA'='#F7EFF6'; '#F0F5F9'='#FFF7FC'; '#F1F6FA'='#FFF7FC'; '#F3F7FB'='#FFF7FC'; '#F4F7FB'='#FFF7FC'; '#FFBF98'='#FF9BBA'; '#FFBD96'='#FF9BBA'; '#FF9D8F'='#FF6D96'; '#FFD18D'='#F6B1D0';
}

# Convert the previous warm neon palette into the quieter graphite, cyan and violet system.
# This keeps existing page code and its contrast while refreshing every page consistently.
$script:ModernColorMap = @{
    '#0B0711'='#0B111A'; '#0C0810'='#0C111A'; '#15101C'='#101722'; '#160B1B'='#101620';
    '#170D1C'='#121A27'; '#17101C'='#121A26'; '#17101D'='#121A26'; '#17111C'='#121A27'; '#17111D'='#121A27';
    '#1A1420'='#171F2C'; '#1C1421'='#192231'; '#201824'='#1D2634'; '#211227'='#1E2434'; '#211725'='#1E2735';
    '#241427'='#20283A'; '#241523'='#202935'; '#271122'='#222941'; '#29192D'='#273247'; '#2A1728'='#273044';
    '#3A2439'='#263348'; '#3B1A2A'='#2B2F48'; '#3C263B'='#2A354B'; '#3D2A42'='#2D3C53'; '#423149'='#34445C';
    '#48203A'='#303C5A'; '#493249'='#35465E'; '#49354D'='#384760'; '#503A54'='#414D69'; '#54213E'='#37445E';
    '#572A51'='#414D69'; '#6A3167'='#6263A8'; '#6E3150'='#5D536A'; '#702343'='#454B6D'; '#8E3974'='#706CB5';
    '#A62D64'='#B56287'; '#D84890'='#62D8C8'; '#F55DA4'='#8B83FF';
    '#FF65A8'='#62D8C8'; '#FF73B7'='#78E0D3'; '#FFABD0'='#B4F1E8'; '#FF8FC4'='#8AE5D9'; '#FF5FA2'='#62D8C8';
    '#FF6AAE'='#66D9CC'; '#FF61A7'='#62D8C8'; '#FFB3D2'='#B4F1E8'; '#FB7FB4'='#9B8BFF'; '#FFB4D3'='#B4F1E8';
    '#B06D8F'='#A7B3C5'; '#FF85BE'='#8B83FF'; '#FF7AB6'='#7F80F2'; '#FF82BA'='#8887F7'; '#FF99C7'='#A8ABFF';
    '#FF91C4'='#A3A8FF'; '#FF7EB8'='#8B83FF'; '#B7A5B6'='#A7B3C5'; '#A08FA5'='#929FB2'; '#A998A8'='#A0ADBF';
    '#AE9BAE'='#A6B2C4'; '#B6A5B5'='#B2BECE'; '#B7A7B7'='#B2BECE'; '#C0AFC0'='#C0CAD7'; '#BDAEBC'='#BBC6D3';
    '#C2B2C1'='#C0CAD7'; '#CDBBCC'='#C8D2DE'; '#D1C0CF'='#CCD6E0'; '#D0BFCE'='#CBD5E0'; '#D1C2D0'='#CCD6E0';
    '#D0C0CE'='#CBD5E0'; '#DDCAD8'='#D8E0E9'; '#DDCDD9'='#D8E0E9'; '#E7A8BF'='#E6B9C9'; '#E7DDE6'='#E3E9F0';
    '#F0E5EF'='#EFF3F7'; '#F6EDF5'='#F3F6FA'; '#FFF2FA'='#F5F7FB'; '#F7F1F6'='#F3F6FA'; '#F4ECF3'='#F0F4F8';
    '#F7EFF6'='#F3F6FA'; '#FFF7FC'='#F8FAFC'; '#FF9BBA'='#F0A5B8'; '#FF6D96'='#EA7694'; '#F6B1D0'='#EDB7CA'
}

function Brush([string]$Color) {
    if ($script:ColorMap.ContainsKey($Color)) { $Color = $script:ColorMap[$Color] }
    if ($script:ModernColorMap.ContainsKey($Color)) { $Color = $script:ModernColorMap[$Color] }
    $Color = Convert-ThemeColor $Color
    $Color = Convert-NebulaAccent $Color
    $converter=New-Object System.Windows.Media.BrushConverter
    return $converter.ConvertFromString($Color)
}

# Titles written in capitals in the page code are shown in normal case; acronyms and product names keep their form.
$script:UiWords = @{ 'NEBULA'='Nebula'; 'ZENIX'='Zenix'; 'WINDOWS'='Windows'; 'DISCORD'='Discord'; 'TEQUILA'='Tequila'; 'ENGINE'='Engine'; 'XESS'='XeSS'; 'REFLEX'='Reflex'; 'STREAMLINE'='Streamline'; 'MENYOO'='Menyoo'; 'VICEHOOK'='ViceHook'; 'UNLOCKER'='Unlocker'; 'EMBER'='Ember'; 'VIOLET'='Violet'; 'GO'='Go'; 'MO'='Mo'; 'VICE'='Vice'; 'CITY'='City'; 'JASON'='Jason'; 'LUCIA'='Lucia' }
foreach ($word in 'GTA','VI','GPU','CPU','RAM','VRAM','FPS','DLSS','DLAA','FSR','RTX','GTX','AMD','NVIDIA','HUD','MFG','ASI','RT','FG','NR','SHA','HDR','TAA','DLL','INI','LOD','LMB','RR','EXE','PC','JSON','URL','ZIP','UI','SSD','ID','VSYNC','SER','RDNA','SDK','CAS','RCAS','PNG','SDR','OK') { $script:UiWords[$word] = $word }
$script:UiCaseCache = @{}
function ConvertTo-UiCase([string]$Text) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return $Text }
    if ($script:UiCaseCache.ContainsKey($Text)) { return $script:UiCaseCache[$Text] }
    $words = [regex]::Matches($Text,'[\p{L}\d]+')
    $caps = 0; $letters = 0
    foreach ($m in $words) { if ($m.Value -cmatch '\p{L}{2}') { $letters++; if ($m.Value -ceq $m.Value.ToUpperInvariant()) { $caps++ } } }
    if ($letters -eq 0 -or $caps * 2 -lt $letters) { $script:UiCaseCache[$Text] = $Text; return $Text }
    $out = New-Object System.Text.StringBuilder; $last = 0
    foreach ($m in $words) {
        $gap = $Text.Substring($last,$m.Index - $last); [void]$out.Append($gap); $last = $m.Index + $m.Length
        $w = $m.Value
        if ($w -ceq $w.ToUpperInvariant() -and $w -cmatch '\p{L}' -and $w -notmatch '\d') {
            if ($script:UiWords.ContainsKey($w)) { $w = $script:UiWords[$w] }
            else { $w = $w.ToLowerInvariant(); if ($m.Index -eq 0 -or $gap -match '[•·:.!?/|«]\s*$' -or $out.ToString().Trim(' ').Length -eq 0) { $w = $w.Substring(0,1).ToUpperInvariant() + $w.Substring(1) } }
        }
        [void]$out.Append($w)
    }
    [void]$out.Append($Text.Substring($last))
    $script:UiCaseCache[$Text] = $out.ToString(); return $script:UiCaseCache[$Text]
}
# Three readable text tones (title, body, note) plus the accent; status colours (green, yellow, red) stay as written.
function Get-TextBrush([string]$Color,[double]$Size,[string]$Weight) {
    $b = Brush $Color
    if ($script:UiTheme -ne 'hologramme') { return $b }
    $c = $b.Color; $max = [Math]::Max($c.R,[Math]::Max($c.G,$c.B)) / 255.0; $min = [Math]::Min($c.R,[Math]::Min($c.G,$c.B)) / 255.0
    $l = ($max + $min) / 2; $d = $max - $min; $sat = 0.0; if ($d -gt 0.0001) { $sat = if ($l -gt 0.5) { $d / (2 - $max - $min) } else { $d / ($max + $min) } }
    $violet = ($c.B -ge $c.R -and $c.B -ge $c.G)
    if ($d -lt 0.14 -or ($violet -and $sat -lt 0.45)) { $hex = $(if ($l -ge 0.86) { '#F5F4FA' } elseif ($l -ge 0.72) { '#CBC9D6' } else { '#A19FB0' }) }
    elseif ($violet) { $hex = $(if ($Weight -ne 'Normal' -and $Size -ge 12) { '#F5F4FA' } else { '#B8A2FF' }) }
    else { return $b }
    return (New-Object System.Windows.Media.BrushConverter).ConvertFromString($hex)
}

function Txt([string]$Text,[double]$Size=13,[string]$Color='#E5EDF5',[string]$Weight='Normal') {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Foreground = Get-TextBrush $Color $Size $Weight
    if ($Size -le 9.5) { $Size = 11 } elseif ($Size -le 10.5) { $Size = 11.5 } elseif ($Size -le 11.5) { $Size = 12.5 } elseif ($Size -le 12.5) { $Size = 13 } elseif ($Size -le 13.5) { $Size = 14 }
    $t.Text = ConvertTo-UiCase $Text; $t.FontSize = $Size
    if ($Weight -ne 'Normal' -and $Size -ge 13) { $t.Margin = [System.Windows.Thickness]::new(0,0,0,4) }
    switch($Weight) {
        'Bold' { $t.FontWeight = [System.Windows.FontWeights]::Bold }
        'SemiBold' { $t.FontWeight = [System.Windows.FontWeights]::SemiBold }
        default { $t.FontWeight = [System.Windows.FontWeights]::Normal }
    }
    $t.FontFamily = [System.Windows.Media.FontFamily]::new($(if ($Weight -in @('Bold','SemiBold')) { 'Segoe UI Variable Display, Segoe UI' } else { 'Segoe UI Variable Text, Segoe UI' }))
    if ($Weight -eq 'Bold') { $t.FontWeight = [System.Windows.FontWeights]::SemiBold }
    $t.TextWrapping = 'Wrap'
    return $t
}

function Panel([double]$Padding=20,[string]$Accent='') {
    $b = New-Object System.Windows.Controls.Border
    $b.CornerRadius = [System.Windows.CornerRadius]::new(16)
    $b.Padding = [System.Windows.Thickness]::new($(if ($Padding -gt 0) { $Padding + 2 } else { 0 }))
    $b.Margin = [System.Windows.Thickness]::new(0,0,14,14)
    if ($null -eq $script:PanelFill) {
        $script:PanelFill = [System.Windows.Media.LinearGradientBrush]::new([System.Windows.Media.Color]::FromArgb(222,27,25,44),[System.Windows.Media.Color]::FromArgb(228,14,14,26),[System.Windows.Point]::new(0,0),[System.Windows.Point]::new(0.6,1)); $script:PanelFill.Freeze()
        $script:PanelEdge = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(34,255,255,255)); $script:PanelEdge.Freeze()
    }
    $b.Background = $script:PanelFill; $b.BorderBrush = $script:PanelEdge; $b.BorderThickness = [System.Windows.Thickness]::new(1)
    if ($script:UiTheme -eq 'ember') {
        $b.CornerRadius = [System.Windows.CornerRadius]::new(14); $b.Effect = $null
        if ($null -eq $script:EmberPanelFill) {
            $fill = New-Object System.Windows.Media.LinearGradientBrush; $fill.StartPoint = [System.Windows.Point]::new(0,0); $fill.EndPoint = [System.Windows.Point]::new(0.85,1)
            [void]$fill.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(240,34,21,13),0))
            [void]$fill.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(236,18,13,10),0.42))
            [void]$fill.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(236,11,9,8),1))
            $fill.Freeze(); $script:EmberPanelFill = $fill
            $edge = New-Object System.Windows.Media.LinearGradientBrush; $edge.StartPoint = [System.Windows.Point]::new(0,0); $edge.EndPoint = [System.Windows.Point]::new(1,1)
            [void]$edge.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(190,251,146,60),0))
            [void]$edge.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(45,249,115,22),0.32))
            [void]$edge.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(22,249,115,22),0.7))
            [void]$edge.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(120,245,158,11),1))
            $edge.Freeze(); $script:EmberPanelEdge = $edge
        }
        $b.Background = $script:EmberPanelFill; $b.BorderBrush = $script:EmberPanelEdge
        $b.RenderTransform = New-Object System.Windows.Media.TranslateTransform
    }
    if ($Accent) {
        # A notice: a soft wash of its colour from the left instead of a coloured outline.
        $ac = (Brush $Accent).Color; $wash = New-Object System.Windows.Media.LinearGradientBrush; $wash.StartPoint = [System.Windows.Point]::new(0,0.5); $wash.EndPoint = [System.Windows.Point]::new(1,0.5)
        $mix = { param($k) [System.Windows.Media.Color]::FromRgb([byte](18 + ($ac.R - 18) * $k),[byte](18 + ($ac.G - 18) * $k),[byte](22 + ($ac.B - 22) * $k)) }
        [void]$wash.GradientStops.Add([System.Windows.Media.GradientStop]::new((& $mix 0.11),0)); [void]$wash.GradientStops.Add([System.Windows.Media.GradientStop]::new((& $mix 0.0),0.7)); $wash.Freeze()
        $b.Background = $wash
    }
    $b.Add_MouseEnter({
        param($s,$e)
        $hover = [System.Windows.Media.SolidColorBrush]::new((ThemeColor @(16,255,255,255)))
        $s.BorderBrush = $hover
        $anim = New-Object System.Windows.Media.Animation.ColorAnimation((ThemeColor @(46,255,255,255)),[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(150)))
        $hover.BeginAnimation([System.Windows.Media.SolidColorBrush]::ColorProperty,$anim)
        if ($s.RenderTransform -is [System.Windows.Media.TranslateTransform] -and -not $s.RenderTransform.IsFrozen) { $s.RenderTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty,(New-Object System.Windows.Media.Animation.DoubleAnimation -2.0,([System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(160))))) }
    })
    $b.Add_MouseLeave({
        param($s,$e)
        $s.BorderBrush = $(if ($script:UiTheme -eq 'ember' -and $null -ne $script:EmberPanelEdge) { $script:EmberPanelEdge } else { $script:PanelEdge })
        if ($s.RenderTransform -is [System.Windows.Media.TranslateTransform] -and -not $s.RenderTransform.IsFrozen) { $s.RenderTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty,(New-Object System.Windows.Media.Animation.DoubleAnimation 0.0,([System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(200))))) }
    })
    return $b
}

function Button([string]$Label,[scriptblock]$Click,[bool]$Primary=$false) {
    $b = New-Object System.Windows.Controls.Button
    $b.Content = (ConvertTo-UiCase $Label); $b.Padding = [System.Windows.Thickness]::new(18,10,18,10)
    $b.Margin = [System.Windows.Thickness]::new(0,8,9,4); $b.HorizontalAlignment = 'Left'; $b.BorderThickness = [System.Windows.Thickness]::new(1)
    if ($Primary) {
        $accentFill = [System.Windows.Media.LinearGradientBrush]::new([System.Windows.Media.Color]::FromRgb(0x8A,0x5C,0xFF),[System.Windows.Media.Color]::FromRgb(0x1F,0x8F,0xC4),[System.Windows.Point]::new(0,0),[System.Windows.Point]::new(1,1))
        $accentFill.Freeze(); $b.Background = $accentFill
    } else { $b.Background = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(190,40,38,58)) }
    $b.BorderBrush = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb($(if($Primary){96}else{34}),255,255,255))
    $b.Foreground = [System.Windows.Media.SolidColorBrush]::new($(if($Primary){[System.Windows.Media.Color]::FromRgb(255,255,255)}else{[System.Windows.Media.Color]::FromRgb(226,224,236)}))
    $b.FontWeight = [System.Windows.FontWeights]::SemiBold; $b.Cursor = [System.Windows.Input.Cursors]::Hand
    $b.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI Variable Text, Segoe UI'); $b.FontSize = 13
    if ($script:UiTheme -eq 'ember') {
        $b.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI Variable Display, Segoe UI'); $b.FontWeight = [System.Windows.FontWeights]::SemiBold
        if ($Primary) {
            $hot = [System.Windows.Media.LinearGradientBrush]::new([System.Windows.Media.Color]::FromRgb(0xFD,0xA4,0x4F),[System.Windows.Media.Color]::FromRgb(0xEA,0x58,0x0C),[System.Windows.Point]::new(0,0),[System.Windows.Point]::new(0,1))
            $hot.Freeze(); $b.Background = $hot; $b.Foreground = Brush '#1A0A00'; $b.BorderBrush = Brush '#FDBA74'; $b.Effect = $null
        } else {
            $b.Background = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(205,30,21,15)); $b.BorderBrush = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(110,180,110,60)); $b.Foreground = Brush '#F5E6D8'
        }
    }
    $b.MinHeight=40; $b.FocusVisualStyle=$null
    if ($null -eq $script:ModernButtonTemplate) {
        $template = @'
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="{x:Type Button}">
  <Grid x:Name="Chrome">
    <Border CornerRadius="14" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" SnapsToDevicePixels="True"/>
    <Border x:Name="Lit" CornerRadius="14" Background="#FFFFFF" Opacity="0"/>
    <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" Margin="{TemplateBinding Padding}" RecognizesAccessKey="True"/>
  </Grid>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True">
      <Trigger.EnterActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetName="Lit" Storyboard.TargetProperty="Opacity" To="0.10" Duration="0:0:0.12"/></Storyboard></BeginStoryboard></Trigger.EnterActions>
      <Trigger.ExitActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetName="Lit" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.18"/></Storyboard></BeginStoryboard></Trigger.ExitActions>
    </Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter TargetName="Chrome" Property="Opacity" Value="0.72"/></Trigger>
    <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Chrome" Property="Opacity" Value="0.45"/></Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
'@
        $script:ModernButtonTemplate = [System.Windows.Markup.XamlReader]::Parse((Convert-ThemeXaml $template))
    }
    $b.Template=$script:ModernButtonTemplate
    $handler = {
        try { & $Click }
        catch {
            $detail = $_.Exception.Message
            try {
                New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
                $entry = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $_.ToString() + [Environment]::NewLine
                [System.IO.File]::AppendAllText((Join-Path $script:LogPath 'ui-errors.log'),$entry,$script:Utf8NoBom)
            } catch { }
            Message ("Cette action a échoué : " + $detail) 'Action échouée' 'Error'
        }
    }.GetNewClosure()
    $b.Add_Click($handler)
    return $b
}

function Set-DarkCombo($Combo) {
    if ($null -eq $script:DarkComboTemplate) {
        $xaml = @"
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="{x:Type ComboBox}">
  <Grid>
    <ToggleButton x:Name="Toggle" Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
      <ToggleButton.Template>
        <ControlTemplate TargetType="{x:Type ToggleButton}">
          <Border x:Name="Box" CornerRadius="10" Background="#1C1C21" BorderBrush="#2C2C33" BorderThickness="1">
            <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,12,0" Data="M 0 0 L 5 5 L 10 0" Stroke="#62D8C8" StrokeThickness="1.8"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Box" Property="BorderBrush" Value="#62D8C8"/></Trigger>
            <Trigger Property="IsChecked" Value="True"><Setter TargetName="Box" Property="BorderBrush" Value="#8B83FF"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </ToggleButton.Template>
    </ToggleButton>
    <ContentPresenter IsHitTestVisible="False" Margin="12,0,30,0" VerticalAlignment="Center" HorizontalAlignment="Left" Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}" TextElement.Foreground="#F0F4F8"/>
    <Popup x:Name="PART_Popup" Placement="Bottom" AllowsTransparency="True" Focusable="False" PopupAnimation="Fade" IsOpen="{TemplateBinding IsDropDownOpen}">
      <Border Margin="0,4,0,0" CornerRadius="10" Background="#17171B" BorderBrush="#353244" BorderThickness="1" MinWidth="{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}" MaxHeight="340">
        <ScrollViewer Margin="4" SnapsToDevicePixels="True"><StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained"/></ScrollViewer>
      </Border>
    </Popup>
  </Grid>
  <ControlTemplate.Triggers>
    <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
"@
        $script:DarkComboTemplate = [System.Windows.Markup.XamlReader]::Parse((Convert-ThemeXaml $xaml))
        $itemXaml = @"
<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="{x:Type ComboBoxItem}">
  <Setter Property="Foreground" Value="#E3E9F0"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="{x:Type ComboBoxItem}">
        <Border x:Name="Row" CornerRadius="7" Padding="10,7" Background="Transparent"><ContentPresenter/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Row" Property="Background" Value="#2C2A3A"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="Row" Property="Background" Value="#4A3488"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
"@
        $script:DarkComboItemStyle = [System.Windows.Markup.XamlReader]::Parse((Convert-ThemeXaml $itemXaml))
    }
    $Combo.Template = $script:DarkComboTemplate
    $Combo.ItemContainerStyle = $script:DarkComboItemStyle
    return $Combo
}

function Style-ComboItem($Item) {
    $Item.Background = Brush '#111B2A'
    $Item.Foreground = Brush '#EDF4FA'
    $Item.Padding = [System.Windows.Thickness]::new(9,6,9,6)
    return $Item
}

function ComboRow([string]$Key,[string]$Label,[string]$Hint,[array]$Options) {
    $grid = New-Object System.Windows.Controls.Grid; $grid.Margin = [System.Windows.Thickness]::new(0,9,0,9)
    $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
    $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::new(204)
    [void]$grid.ColumnDefinitions.Add($c1); [void]$grid.ColumnDefinitions.Add($c2)
    $text = New-Object System.Windows.Controls.StackPanel
    [void]$text.Children.Add((Txt $Label 12 '#E1E9F1' 'SemiBold'))
    $text.Margin = [System.Windows.Thickness]::new(0,0,18,0); [void]$text.Children.Add((Txt $Hint 10 '#8294A7'))
    [void]$grid.Children.Add($text)
    $combo = New-Object System.Windows.Controls.ComboBox; $combo.Height = 39; $combo.VerticalContentAlignment = 'Center'
    $combo.Padding = [System.Windows.Thickness]::new(10,4,10,4); $combo.FontSize=12; $combo.FontWeight=[System.Windows.FontWeights]::SemiBold
    $combo.Background = Brush '#0A1421'; $combo.Foreground = Brush '#E8F0F7'; $combo.BorderBrush = Brush '#34485C'
    $combo = Set-DarkCombo $combo
    foreach($pair in $Options) { $item = New-Object System.Windows.Controls.ComboBoxItem; $item.Content=$pair[0]; $item.Tag=[string]$pair[1]; $item=Style-ComboItem $item; [void]$combo.Items.Add($item) }
    if ($Key -in $script:LaunchComboKeys) { $value = [string]$script:Config.launch.$Key }
    else { $value = [string]$script:Ini[$Key.ToLowerInvariant()] }
    if ([string]::IsNullOrWhiteSpace($value)) { $value = 'default' }
    if ($value -ne 'default' -and ($script:VodkaPictureKeys.Contains($Key) -or $script:VodkaUntestedKeys.Contains($Key)) -and -not (Test-VodkaValue $Key $value)) {
        $converted = (Get-LegacyConversion $script:Ini).Edits[$Key]
        if ($null -ne $converted) { $value = [string]$converted }
    }
    if ($Key -eq 'subrenderWorkers' -and [string]::IsNullOrWhiteSpace([string]$script:Config.launch.subrenderWorkers)) { $value = '8' }
    # A value set elsewhere (F10, the the engine launcher, by hand) that this list does not offer stays selectable as is,
    # so « Appliquer » never replaces it by accident. Values the engine refuses are not offered back.
    $listed = $false; foreach($existing in $combo.Items) { if([string]$existing.Tag -eq $value) { $listed = $true; break } }
    if (-not $listed -and $value -ne 'default') {
        $isVodkaKey = $script:VodkaPictureKeys.Contains($Key) -or $script:VodkaUntestedKeys.Contains($Key)
        if (-not $isVodkaKey -or (Test-VodkaValue $Key $value)) {
            $item = New-Object System.Windows.Controls.ComboBoxItem; $item.Content = ($value + '  (valeur actuelle)'); $item.Tag = $value; $item = Style-ComboItem $item; [void]$combo.Items.Add($item)
        }
    }
    Select-Combo $combo $value
    # The VRAM estimate follows the selection live; it only reads the controls.
    $combo.Add_SelectionChanged({ Update-VramGuard })
    [System.Windows.Controls.Grid]::SetColumn($combo,1); [void]$grid.Children.Add($combo)
    $script:Controls[$Key]=$combo
    return $grid
}

function Select-Combo($Combo,[string]$Value) {
    foreach($item in $Combo.Items) { if([string]$item.Tag -eq $Value) { $Combo.SelectedItem=$item; return } }
    # A value the list does not offer (one the engine refuses, say) shows as "default" instead of silently becoming the first choice.
    foreach($item in $Combo.Items) { if([string]$item.Tag -eq 'default') { $Combo.SelectedItem=$item; return } }
    if ($Combo.Items.Count -gt 0) { $Combo.SelectedIndex=0 }
}

function Get-ComboValue($Combo) {
    if ($null -eq $Combo -or $null -eq $Combo.SelectedItem) { return '' }
    if ($null -ne $Combo.SelectedItem.Tag) { return [string]$Combo.SelectedItem.Tag }
    return [string]$Combo.SelectedItem.Content
}

function Set-DrivingPreset([switch]$Quiet) {
    $hw = $script:HardwareProfile
    $modelPreset = [string]$hw.DlssPreset
    if ([string]::IsNullOrWhiteSpace($modelPreset)) { $modelPreset = 'default' }
    if ($null -eq $script:Config.launch.PSObject.Properties['dlssPreset']) { $script:Config.launch | Add-Member -NotePropertyName dlssPreset -NotePropertyValue $modelPreset -Force }
    else { $script:Config.launch.dlssPreset = $modelPreset }
    if($script:Controls.ContainsKey('dlssPreset')) { Select-Combo $script:Controls['dlssPreset'] $modelPreset }
    if($script:Controls.ContainsKey('frame_generator')) { Select-Combo $script:Controls['frame_generator'] ([string]$hw.PreferredFrameGenerator) }
    if($script:Controls.ContainsKey('frame_generation')) { Select-Combo $script:Controls['frame_generation'] ([string]$hw.FrameGeneration) }
    if($hw.IsRtx30 -and $hw.UseMfgUnlocker -and $script:Controls.ContainsKey('frame_generator')) { Select-Combo $script:Controls['frame_generator'] 'dlss' }
    if($script:Controls.ContainsKey('resolution')) { Select-Combo $script:Controls['resolution'] ([string]$hw.Resolution) }
    if($script:Controls.ContainsKey('upscaler')) { Select-Combo $script:Controls['upscaler'] ([string]$hw.PreferredUpscaler) }
    if($script:Controls.ContainsKey('upscaler_mode')) { Select-Combo $script:Controls['upscaler_mode'] ([string]$hw.UpscalerMode) }
    if($script:Controls.ContainsKey('frame_rate')) { Select-Combo $script:Controls['frame_rate'] ([string]$hw.FrameRate) }
    if($script:Controls.ContainsKey('subrenderWorkers')) { Select-Combo $script:Controls['subrenderWorkers'] ([string]$hw.Workers) }
    if($script:Controls.ContainsKey('shaderPrepMode')) { Select-Combo $script:Controls['shaderPrepMode'] 'balanced' }
    if($script:Controls.ContainsKey('texture_detail')) { Select-Combo $script:Controls['texture_detail'] ([string]$hw.TextureDetail) }
    if($script:Controls.ContainsKey('draw_scale')) { Select-Combo $script:Controls['draw_scale'] '0.9' }
    if($script:Controls.ContainsKey('crowd_density')) { Select-Combo $script:Controls['crowd_density'] '0.75' }
    if($script:Controls.ContainsKey('traffic_density')) { Select-Combo $script:Controls['traffic_density'] '0.75' }
    if($script:Controls.ContainsKey('upscaler_sharpening')) { Select-Combo $script:Controls['upscaler_sharpening'] '0.4' }
    foreach($key in @('motion_blur','depth_of_field','aim_vignette')) { if($script:Controls.ContainsKey($key)) { Select-Combo $script:Controls[$key] 'off' } }
    if(-not $hw.IsNvidiaRtx -and $script:Controls.ContainsKey('reflex')) { Select-Combo $script:Controls['reflex'] 'default' }
    if($script:Controls.ContainsKey('lazyPipelines')) { $script:Controls['lazyPipelines'].IsChecked = $false }
    if($script:Controls.ContainsKey('useMfgUnlocker')) { $script:Controls['useMfgUnlocker'].IsChecked = [bool]$hw.UseMfgUnlocker }
    if(-not $Quiet) { Message ('Profil net/stable adapté à ' + $hw.GpuName + ' : ' + [string]$hw.Resolution + ', ' + [string]$hw.PreferredUpscaler + ' ' + [string]$hw.UpscalerMode + ', Frame Generation ' + [string]$hw.FrameGeneration + '. Enregistre-le seulement si tu veux activer ce profil; Nebula crée une copie des réglages actuels lors de la sauvegarde.') 'Profil matériel Nebula' 'Information' }
}

function Get-GraphicsPresetValues([string]$Preset) {
    $hw = $script:HardwareProfile
    $vram = [int]$hw.VramGb
    $small = ($vram -eq 0 -or $vram -le 8)
    $screenIs1440p = ([int]$hw.DisplayWidth -ge 2560 -and [int]$hw.DisplayHeight -ge 1440)
    $screenIs4k = ([int]$hw.DisplayWidth -ge 3840 -and [int]$hw.DisplayHeight -ge 2160)
    # Output at the monitor's own size when the card can afford it: a 1080p picture stretched on a
    # 1440p panel is blurrier than 1440p output upscaled by DLSS/FSR from a lower render size.
    if ($vram -ge 12 -and $screenIs4k) { $resolution = '3840x2160' }
    elseif ($vram -ge 8 -and $screenIs1440p) { $resolution = '2560x1440' }
    else { $resolution = '1920x1080' }
    $upscaler = [string]$hw.PreferredUpscaler
    if ($upscaler -notin @('dlss','fsr')) { $upscaler = 'default' }
    $dlssPreset = [string]$hw.DlssPreset
    if ([string]::IsNullOrWhiteSpace($dlssPreset)) { $dlssPreset = 'default' }
    $canDlssFg = [bool]($hw.HasStreamline -and ($hw.IsRtx40 -or $hw.IsRtx50))
    $values = [ordered]@{
        resolution=$resolution; upscaler=$upscaler; upscaler_mode='quality'; dlssPreset=$dlssPreset
        frame_rate='60'; frame_generation='off'; reflex=$(if($hw.IsNvidiaRtx){'on'}else{'default'})
        texture_detail=$(if($small){'1 level down'}else{'full'}); rt='hardware'
        reflection_quality=$(if($small){'medium'}else{'high'})
        draw_scale='0.9'; crowd_density='0.85'; traffic_density='0.85'; upscaler_sharpening='0.3'
        motion_blur='off'; depth_of_field='off'; heat_haze='off'
    }
    switch ($Preset) {
        'Économie' {
            $values.upscaler_mode=if($resolution -eq '1920x1080'){'balanced'}else{'performance'}
            $values.texture_detail=if($small){'2 levels down'}else{'1 level down'}
            $values.rt='hardware'; $values.reflection_quality='low'; $values.draw_scale='0.8'; $values.crowd_density='0.65'; $values.traffic_density='0.65'
            $values.upscaler_sharpening='0.4'
        }
        'Performances' {
            $values.upscaler_mode=if($resolution -eq '1920x1080'){'quality'}else{'balanced'}
            $values.rt='hardware'; $values.reflection_quality='low'; $values.draw_scale='0.8'; $values.crowd_density='0.75'; $values.traffic_density='0.75'
            # DLSS Frame Generation 2x is official on RTX 40/50; it doubles shown frames, not the game's own rate.
            if ($canDlssFg -and $upscaler -eq 'dlss') { $values.frame_generation='2x'; $values.frame_generator='dlss' }
            $values.upscaler_sharpening='0.4'
        }
        'Équilibré' {
            if ($resolution -eq '3840x2160') { $values.upscaler_mode='balanced' }
            if ($small) { $values.rt='hardware'; $values.reflection_quality='medium' }
        }
        'Qualité' {
            if ($resolution -eq '3840x2160') { $values.upscaler_mode='balanced' }
            $values.reflection_quality=if($small){'high'}else{'ultra'}
            $values.draw_scale='1.0'; $values.crowd_density='1.0'; $values.traffic_density='1.0'
            $values.ray_reconstruction=if($hw.IsNvidiaRtx -and $upscaler -eq 'dlss' -and -not $small){'on'}else{'off'}
            $values.anisotropy='16'  # sharp roads and floors at an angle (engine with LARP_ANISOTROPY)
        }
        'DLSS 5' {
            # DLSS 5 Neural Rendering redraws the finished picture; ray tracing (the largest GPU cost measured in
            # the logs) goes off on 8 GB cards to pay for it, Frame Generation doubles the frames shown.
            $values.upscaler='dlss'
            $values.upscaler_mode='quality'
            if (Test-Dlss5Viable) {
                $values.neural_rendering='on'; $values.neural_rendering_scale=if($vram -ge 20){'75%'}else{'50%'}
                $values.rt='hardware'; $values.reflection_quality='high'
            } else {
                # Too heavy for this card: the full, sharp picture without the neural model.
                $values.neural_rendering='off'
                $values.rt='hardware'
                $values.reflection_quality='high'
            }
            $values.ray_reconstruction='off'
            $values.texture_detail=if($small){'1 level down'}else{'full'}
            $values.draw_scale='1.0'; $values.crowd_density='1.0'; $values.traffic_density='1.0'
            $values.upscaler_sharpening='0.3'
            if ($canDlssFg) { $values.frame_generation='2x'; $values.frame_generator='dlss' }
        }
        'Qualité maximale' {
            $values.texture_detail=if($small){'1 level down'}else{'full'}
            $values.reflection_quality=if($small){'high'}else{'ultra'}
            $values.upscaler_mode=if($resolution -eq '3840x2160'){'quality'}elseif($small){'quality'}else{'native'}
            $values.draw_scale='1.0'; $values.crowd_density='1.0'; $values.traffic_density='1.0'
            $values.ray_reconstruction=if($hw.IsNvidiaRtx -and $upscaler -eq 'dlss'){'on'}else{'off'}
            $values.aim_vignette='off'
            $values.anisotropy='16'
            if ($vram -eq 0 -or $vram -le 6) {
                $values.resolution='1920x1080'; $values.texture_detail='2 levels down'; $values.rt='hardware'
                $values.reflection_quality='low'; $values.upscaler_mode='balanced'; $values.draw_scale='0.9'
                $values.crowd_density='0.85'; $values.traffic_density='0.85'; $values.ray_reconstruction='off'
            }
        }
    }
    return $values
}

# Turns every blur the engine can turn off: motion blur, depth of field, heat haze, the two vignettes and the
# dark edges, and keeps a light sharpening after DLSS/FSR. Only the on-screen controls change.
function Apply-SharpImage {
    foreach ($key in @('motion_blur','depth_of_field','heat_haze','vignette','aim_vignette','dark_edges')) {
        if ($script:Controls.ContainsKey($key)) { Select-Combo $script:Controls[$key] 'off' }
    }
    if ($script:Controls.ContainsKey('upscaler_sharpening') -and (Get-ComboValue $script:Controls.upscaler_sharpening) -in @('default','off','')) { Select-Combo $script:Controls.upscaler_sharpening '0.3' }
    if ($script:Controls.ContainsKey('upscaler_sharpener')) { Select-Combo $script:Controls.upscaler_sharpener 'rcas' }
    if ($script:Controls.ContainsKey('mipBias')) { Select-Combo $script:Controls.mipBias 'auto' }
    if ($script:Controls.ContainsKey('upscaler_mode') -and (Get-ComboValue $script:Controls.upscaler_mode) -in @('performance','ultra performance') -and [int]$script:HardwareProfile.VramGb -ge 8) { Select-Combo $script:Controls.upscaler_mode 'balanced' }
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Image nette sélectionnée : flou de mouvement, profondeur de champ, mirage de chaleur, vignettes et bords sombres désactivés; netteté RCAS 0.3; textures au LOD NVIDIA (mip bias auto). Si des blocs carrés apparaissent sur les bords, réactive « Bords sombres » (option partielle dans Nebula Engine). Rien n''est écrit avant « Appliquer ».' }
}

# A transparent estimate, not a measurement: it lists what weighs on video memory and frame time on this
# card, with the internal render size the upscaler really uses. the engine has no hard VRAM cap; the engine's F9 overlay
# in game shows the real usage.
function Get-VramGuard {
    $hw = $script:HardwareProfile
    $vram = [int]$hw.VramGb
    $res = if ($script:Controls.ContainsKey('resolution')) { Get-ComboValue $script:Controls.resolution } else { [string]$script:Config.launch.resolution }
    $ultra = if ($script:Controls.ContainsKey('ultrawide')) { [bool]$script:Controls.ultrawide.IsChecked } else { [bool]$script:Config.launch.ultrawide }
    $outW = [int]$hw.DisplayWidth; $outH = [int]$hw.DisplayHeight
    $sent = Get-LaunchResolution ([pscustomobject]@{ resolution=$res; ultrawide=$ultra })
    if ($sent -match '^(\d+)x(\d+)$') { $outW = [int]$Matches[1]; $outH = [int]$Matches[2] }
    $get = { param($k,$d) if ($script:Controls.ContainsKey($k)) { $v = Get-ComboValue $script:Controls[$k]; if ([string]::IsNullOrWhiteSpace($v)) { $d } else { $v } } else { $d } }
    $upscaler = & $get 'upscaler' 'default'; $mode = & $get 'upscaler_mode' 'default'; $tex = & $get 'texture_detail' 'default'
    $rt = & $get 'rt' ([string]$script:Config.launch.rt); $fg = & $get 'frame_generation' 'off'; $rr = & $get 'ray_reconstruction' 'default'
    $refl = & $get 'reflection_quality' 'default'
    $scale = if ($upscaler -in @('dlss','fsr','xess') -and $script:UpscalerScale.ContainsKey($mode)) { [double]$script:UpscalerScale[$mode] } elseif ($upscaler -in @('dlss','fsr','xess')) { 2.0/3.0 } else { 2.0/3.0 }
    $renderW = [int]([Math]::Round($outW * $scale / 16) * 16); $renderH = [int]([Math]::Round($outH * $scale / 16) * 16)
    $points = 0; $notes = New-Object 'System.Collections.Generic.List[string]'
    $pixels = $outW * $outH
    if ($pixels -gt 2560 * 1440) { $points += 3; [void]$notes.Add("Sortie ${outW}×${outH} : les tampons de sortie, de génération d'images et de l'UI suivent cette taille.") }
    elseif ($pixels -gt 1920 * 1080) { $points += 1 }
    if (-not $ultra -and $outW -gt [int]$hw.DisplayWidth) { $points += 2; [void]$notes.Add("La sortie dépasse l'écran (${outW} px pour un écran de $($hw.DisplayWidth) px) : coût sans gain visible.") }
    if ($upscaler -eq 'off') { [void]$notes.Add('Upscaler du jeu (TAAU) : pas de DLSS/FSR actif.') }
    elseif ($upscaler -notin @('dlss','fsr','xess')) { [void]$notes.Add('Upscaler non choisi : Nebula Engine garde sa valeur par défaut.') }
    if ($mode -eq 'native' -and $upscaler -in @('dlss','fsr','xess')) { $points += 2; [void]$notes.Add('DLAA / natif : rendu interne à pleine taille, le plus coûteux.') }
    if ($rt -eq 'hardware') { $points += 2; [void]$notes.Add('Ray tracing matériel actif : structures BVH en VRAM et coût GPU important en ville.') }
    if ($tex -in @('full','default')) { $points += 2; [void]$notes.Add('Textures complètes : chaque niveau en moins retire environ les trois quarts de la mémoire des textures proches (doc Nebula Engine).') }
    if ($fg -ne 'off' -and $fg -ne 'default') { $points += 1; [void]$notes.Add("Frame Generation $fg : tampons supplémentaires; images affichées en plus, pas d'images calculées.") }
    if ($rr -eq 'on') { $points += 1; [void]$notes.Add('Ray Reconstruction : modèle DLSS-RR chargé en plus du DLSS.') }
    if ($refl -eq 'ultra') { $points += 1 }
    $nr = & $get 'neural_rendering' 'default'

    if ($nr -eq 'on') { $points += 2; [void]$notes.Add('DLSS 5 Neural Rendering : modèle neuronal en plus, Nebula Engine prévient qu''il coûte FPS et VRAM.') }
    $draw = & $get 'draw_scale' 'default'; $drawN = 0.0
    if ([double]::TryParse(([string]$draw).TrimEnd('%'),[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$drawN)) { if (([string]$draw).EndsWith('%')) { $drawN = $drawN / 100 }; if ($drawN -gt 1.0) { $points += 1; [void]$notes.Add('Distance de dessin au-dessus de 100 % : plus d''objets et de textures chargés au loin.') } }
    if ($fg -in @('3x','4x') -and -not $hw.NativeMfg) { [void]$notes.Add("Frame Generation $fg sans RTX 50 : passe par MFG-Unlocker (tiers); le pilote peut limiter à 2×.") }
    $budget = if ($vram -ge 16) { 99 } elseif ($vram -ge 12) { 9 } elseif ($vram -ge 10) { 7 } elseif ($vram -ge 8) { 6 } elseif ($vram -gt 0) { 4 } else { 4 }
    $level = if ($points -ge $budget + 2) { 'ÉLEVÉ' } elseif ($points -ge $budget) { 'MOYEN' } else { 'FAIBLE' }
    $reserve = [int](& $get 'vramReserveMb' ([string]$script:Config.launch.vramReserveMb))
    if ($reserve -gt 0 -and $vram -gt 0) { [void]$notes.Add(('Réserve active : Nebula Engine vise au plus {0} Mo (--card-budget), {1} Mo laissés aux autres programmes.' -f ($vram * 1024 - $reserve),$reserve)) }
    if ($level -ne 'FAIBLE' -and $vram -gt 0 -and $vram -le 8) {
        $tips = New-Object 'System.Collections.Generic.List[string]'
        if ($rt -eq 'hardware') { [void]$tips.Add('ray tracing désactivé') }
        if ($tex -in @('full','default')) { [void]$tips.Add('textures « 1 niveau en moins »') }
        if ($pixels -gt 2560 * 1440 -or (-not $ultra -and $outW -gt [int]$hw.DisplayWidth)) { [void]$tips.Add('sortie à la taille de l''écran') }
        if ($mode -eq 'native') { [void]$tips.Add('mode Quality au lieu de DLAA') }
        if ($reserve -eq 0) { [void]$tips.Add('réserve VRAM de 1 Go si un navigateur ou OBS reste ouvert') }
        if ($rr -eq 'on') { [void]$tips.Add('Ray Reconstruction désactivée') }
        [void]$tips.Add('ou le bouton « Garde-fou ' + $vram + ' Go » qui fait tout ça en gardant le ray tracing')
        if ($tips.Count -gt 0) { [void]$notes.Add('Conseil pour ' + $vram + ' Go : ' + ($tips -join ', ') + '.') }
    }
    $vramText = if ($vram -gt 0) { "$vram Go" } else { 'VRAM inconnue' }
    $summary = "Risque VRAM $level pour $vramText • sortie ${outW}×${outH} • rendu interne ≈ ${renderW}×${renderH}"
    return [pscustomobject]@{ Level=$level; Points=$points; Budget=$budget; Summary=$summary; Notes=$notes; RenderW=$renderW; RenderH=$renderH }
}

# One click for cards of 8 GB or less: keeps ray tracing (the engine 0.7.6 fixed its memory use) and the sharp
# picture, and removes what fills the card first: full textures, output above the screen, DLAA, the RR model.
# The engine targets a lower card budget (--card-budget) so its streaming gives memory back before it overflows.
# One click for 8 GB cards at 1440p: less VRAM, sharper picture, more real frames, less latency.
# What weighs most on an 8 GB card in the engine 0.7.6 is hardware ray tracing (BVH in VRAM, GPU time) and
# Frame Generation 3x/4x (buffers, and on RTX 40 three generated frames for one real frame). Without them,
# the memory goes back to the textures (1 level down instead of 2), and the real frame rate rises, which is
# what lowers latency. DLSS stays on (Quality); sharpening 0.3 instead of 1 avoids halos and shimmer.
# DLSS 5 on an 8 GB card: in the logs of this PC the model ran at 2560x1440 (100 %) and left 4 to 9 real frames a
# second, or the engine turned it off for lack of video memory. At 25 % the model does less work (the engine: « lower settings reduce GPU work and fine detail »).
# The room comes from what costs most here: ray tracing, Frame Generation (and MFG-Unlocker), full textures.
function Apply-Dlss5TrialProfile {
    $set = { param($k,$v) if ($script:Controls.ContainsKey($k) -and $script:Controls[$k] -is [System.Windows.Controls.ComboBox] -and $script:Controls[$k].IsEnabled) { Select-Combo $script:Controls[$k] $v } }
    if (-not ($script:Controls.ContainsKey('neural_rendering') -and $script:Controls.neural_rendering.IsEnabled)) {
        Message 'Le modèle DLSS 5 de Nebula Engine n''est pas installé : utilise d''abord « Graphismes DLSS 5 » sur l''accueil, qui le télécharge (même source et même empreinte que Nebula Engine).' 'Essai DLSS 5' 'Information'; return
    }
    & $set 'upscaler' 'dlss'
    & $set 'upscaler_mode' 'balanced'
    & $set 'neural_rendering' 'on'
    & $set 'neural_rendering_scale' '25%'
    & $set 'ray_reconstruction' 'off'
    & $set 'rt' 'hardware'  # RT off breaks indoor lighting (VODKA CHANGELOG 0.4.5)
    & $set 'frame_generation' $(if ($script:HardwareProfile.IsRtx40 -and [bool]$script:HardwareProfile.HasStreamline -and (Test-Dlss5WithFrameGen '2x' $false)) { '2x' } else { 'off' })
    & $set 'mfgMultiplier' 'auto'
    if ($script:Controls.ContainsKey('useMfgUnlocker') -and $script:Controls.useMfgUnlocker.IsEnabled) { $script:Controls.useMfgUnlocker.IsChecked = $false }
    & $set 'texture_detail' '1 level down'
    & $set 'upscaler_sharpening' '0.3'
    & $set 'upscaler_sharpener' 'rcas'
    & $set 'reflex' 'on'
    foreach ($key in @('motion_blur','depth_of_field','heat_haze')) { & $set $key 'off' }
    $script:VramTrimUndo = @()
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Essai DLSS 5 sélectionné : le vrai DLSS 5 de Nebula Engine avec son modèle à 25 %, ray tracing gardé (le couper casse l''éclairage des intérieurs) (au lieu de 100 % dans tes parties précédentes : moins de travail pour la carte, un peu moins de détails fins), DLSS Équilibré, Frame Generation et MFG-Unlocker coupés (avec eux, Nebula Engine met DLSS 5 en pause), textures 1 niveau en moins, Reflex. Ce n''est pas garanti : après la partie, l''accueil montre si DLSS 5 a tenu et tes vraies FPS. Rien n''est écrit avant « Appliquer ».' }
}

function Apply-SharpFluidProfile {
    $set = { param($k,$v) if ($script:Controls.ContainsKey($k) -and $script:Controls[$k] -is [System.Windows.Controls.ComboBox] -and $script:Controls[$k].IsEnabled) { Select-Combo $script:Controls[$k] $v } }
    & $set 'rt' 'hardware'  # RT off breaks indoor lighting (VODKA CHANGELOG 0.4.5)
    & $set 'texture_detail' '1 level down'
    & $set 'upscaler' 'dlss'
    & $set 'upscaler_mode' 'quality'
    & $set 'upscaler_sharpening' '0.3'
    & $set 'upscaler_sharpener' 'rcas'
    & $set 'mipBias' 'auto'
    & $set 'ray_reconstruction' 'off'
    & $set 'neural_rendering' 'off'
    $fgNow = if ($script:Controls.ContainsKey('frame_generation')) { Get-ComboValue $script:Controls.frame_generation } else { 'off' }
    if ($fgNow -in @('3x','4x')) { & $set 'frame_generation' '2x' }
    # MFG-Unlocker at 5x/6x overrides the frame generation chosen above (1.11.2 and earlier kept 6x): follow it again.
    & $set 'mfgMultiplier' 'auto'
    & $set 'reflex' 'on'  # boost + Frame Generation: 512 of 797 hitches held by Reflex (~37 ms each) in a 1 h session here
    & $set 'crowd_density' '1.0'
    & $set 'vramReserveMb' '1024'
    foreach ($key in @('motion_blur','depth_of_field','heat_haze')) { & $set $key 'off' }
    $script:VramTrimUndo = @()
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Net + fluide sélectionné : ray tracing gardé en Matériel (le couper casse l''éclairage des intérieurs, d''après Nebula Engine), textures 1 niveau en moins au lieu de 2 (plus nettes), DLSS Quality gardé, netteté 0.3 au lieu de 1 (pas de halos ni de scintillement), Frame Generation 2× au lieu de 3× à 6× (moins de latence, MFG-Unlocker remis sur « Comme la Frame Generation »), DLSS 5 coupé, Reflex activé (Boost retenait l''image : 512 saccades sur 797 dans une partie d''une heure ici), foule 100 %, réserve 1 Go, flous coupés. Rien n''est écrit avant « Appliquer ».' }
}

function Apply-SmallVramGuard {
    $hw = $script:HardwareProfile
    if ($script:Controls.ContainsKey('texture_detail') -and (Get-ComboValue $script:Controls.texture_detail) -in @('full','default')) { Select-Combo $script:Controls.texture_detail '1 level down' }
    if ($script:Controls.ContainsKey('resolution')) { $res = Get-ComboValue $script:Controls.resolution; if ($res -match '^(\d+)x' -and [int]$Matches[1] -gt [int]$hw.DisplayWidth) { Select-Combo $script:Controls.resolution 'default' } }
    if ($script:Controls.ContainsKey('upscaler_mode') -and (Get-ComboValue $script:Controls.upscaler_mode) -eq 'native') { Select-Combo $script:Controls.upscaler_mode 'quality' }
    if ($script:Controls.ContainsKey('ray_reconstruction')) { Select-Combo $script:Controls.ray_reconstruction 'off' }
    if ($script:Controls.ContainsKey('neural_rendering')) { Select-Combo $script:Controls.neural_rendering 'default' }
    if ($script:Controls.ContainsKey('reflection_quality') -and (Get-ComboValue $script:Controls.reflection_quality) -eq 'ultra') { Select-Combo $script:Controls.reflection_quality 'high' }
    if ($script:Controls.ContainsKey('vramReserveMb') -and (Get-ComboValue $script:Controls.vramReserveMb) -eq '0') { Select-Combo $script:Controls.vramReserveMb '1024' }
    if ($script:Controls.ContainsKey('mipBias')) { Select-Combo $script:Controls.mipBias 'auto' }
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Garde-fou ' + [int]$hw.VramGb + ' Go sélectionné : textures 1 niveau en moins (≈ −75 % sur les textures proches selon Nebula Engine), sortie pas plus grande que l''écran, Quality au lieu de DLAA, Ray Reconstruction coupée, reflets ultra → élevés, budget VRAM du moteur abaissé de 1 Go (--card-budget), netteté des textures NVIDIA. Ray tracing et image nette gardés. Rien n''est écrit avant « Appliquer ».' }
}

function Get-VramFit([hashtable]$Override = @{}) {
    $hw = $script:HardwareProfile
    $get = { param($k,$d) if ($Override.ContainsKey($k)) { return [string]$Override[$k] }; if ($script:Controls.ContainsKey($k)) { $v = Get-ComboValue $script:Controls[$k]; if ([string]::IsNullOrWhiteSpace($v)) { $d } else { $v } } else { $d } }
    $console = & $get 'console' ([string]$script:Config.launch.console); $x = $console -eq 'series-x'
    $res = & $get 'resolution' ([string]$script:Config.launch.resolution)
    $ultra = if ($script:Controls.ContainsKey('ultrawide')) { [bool]$script:Controls.ultrawide.IsChecked } else { [bool]$script:Config.launch.ultrawide }
    $outW = [int]$hw.DisplayWidth; $outH = [int]$hw.DisplayHeight
    $sent = Get-LaunchResolution ([pscustomobject]@{ resolution=$res; ultrawide=$ultra })
    if ($sent -match '^(\d+)x(\d+)$') { $outW = [int]$Matches[1]; $outH = [int]$Matches[2] }
    $nvidia = [bool]$hw.IsNvidiaRtx
    $up = & $get 'upscaler' 'default'
    $dlss = $nvidia -and $up -in @('dlss','default')
    $mode = & $get 'upscaler_mode' 'default'
    $eff = if ($mode -in @('default','auto')) { if ($x) { 'performance' } else { 'quality' } } else { $mode }
    $fgSel = & $get 'frame_generation' 'off'
    $fg = switch ($fgSel) { '2x' { 45 } '3x' { 60 } '4x' { 75 } default { 0 } }
    $segs = New-Object 'System.Collections.Generic.List[object]'
    $add = { param($id,$label,$cost,$kind) if ($cost -gt 0) { [void]$segs.Add([pscustomobject]@{ Id=$id; Label=$label; Cost=[int]$cost; Kind=$kind }) } }
    & $add 'console' $(if ($x) { 'Base Series X' } else { 'Base Series S' }) $(if ($x) { 570 } else { 540 }) 'base'
    $pixels = [double]$outW * $outH
    $outCost = if ($pixels -le 0) { 0 } elseif ($pixels -le 3686400) { [Math]::Round([Math]::Max(0.0,$pixels - 2073600) * 50 / 1612800) } else { 50 + [Math]::Round(($pixels - 3686400) * 60 / 4608000) }
    & $add 'resolution' ("Sortie ${outW}×${outH}") $outCost 'base'
    if ($dlss -and (& $get 'ray_reconstruction' 'default') -eq 'on') { & $add 'ray_reconstruction' 'Ray Reconstruction' 90 'experimental' }
    if ($nvidia -and $up -ne 'off' -and (& $get 'neural_rendering' 'default') -eq 'on') { & $add 'neural_rendering' 'Neural Rendering (DLSS 5)' 80 'experimental' }
    & $add 'frame_generation' ('Frame Generation ' + $fgSel) $fg 'feature'
    if ($nvidia -and $up -ne 'off' -and (& $get 'frame_warp' 'default') -eq 'on' -and ($fg -eq 0 -or (& $get 'frame_generator' 'default') -in @('default','dlss'))) { & $add 'frame_warp' 'Reflex 2 Frame Warp' 25 'experimental' }
    if ($dlss) { & $add 'upscaler_mode' ('Mode DLSS ' + $eff) $(switch ($eff) { 'quality' { 15 } 'ultra quality' { 30 } 'native' { 45 } default { 0 } }) 'feature' }
    # Measured: what the card really held in the last session beyond the engine's own estimate for it (textures, the world).
    $source = 'modèle ' + $script:EngineName + ' ' + $script:VodkaVersion + ' (mesure à la prochaine partie)'
    $m = Get-MeasuredVram
    if ($null -ne $m) {
        $tex = & $get 'texture_detail' 'default'; if ($tex -eq 'default') { $tex = 'full' }
        $levels = @{ 'full'=0; '1 level down'=1; '2 levels down'=2 }
        $gap = $m.GapCost
        if ($levels.ContainsKey($tex) -and $levels.ContainsKey($m.Texture) -and $levels[$tex] -ne $levels[$m.Texture]) {
            # Each level down takes about three quarters off the nearest textures (the engine settings.ini); the measured gap is
            # mostly those textures, so scale it by a quarter per level down and four times per level up.
            $gap = [int][Math]::Round($gap * [Math]::Pow(0.25,$levels[$tex] - $levels[$m.Texture]))
        }
        $gap = [Math]::Min(250,[Math]::Max(0,$gap))
        & $add 'measured' ('Mesuré en plus (textures ' + $tex + ')') $gap 'measured'
        $source = 'modèle ' + $script:EngineName + ' ' + $script:VodkaVersion + ' + ta partie du ' + $m.When.ToString('dd/MM HH:mm') + ' (' + $m.CardMb + ' Mo mesurés)'
    }
    $estimate = 0; foreach ($s in $segs) { $estimate += $s.Cost }
    $total = [int][Math]::Round([double]$hw.VramGb * 100)
    $budget = [int][Math]::Round($total * 88 / 100)
    if ($null -ne $m -and $m.BudgetCost -gt 0 -and $m.BudgetCost -lt $budget) { $budget = $m.BudgetCost }
    $over = $budget -gt 0 -and $estimate -ge $budget
    $tight = $budget -gt 0 -and $estimate + 55 -ge $budget
    $verdict = if ($over) { 'over' } elseif ($tight) { 'tight' } else { 'fits' }
    return [pscustomobject]@{ Verdict=$verdict; Estimate=$estimate; Budget=$budget; Total=$total; Segments=$segs; IsSeriesX=$x; Values=@{}; Source=$source }
}

# The last session's peak card memory against the engine's estimate for that session, read at most every 30 s.
$script:MeasuredVram = $null; $script:MeasuredVramAt = [datetime]::MinValue
function Get-MeasuredVram {
    if (([datetime]::Now - $script:MeasuredVramAt).TotalSeconds -lt 30) { return $script:MeasuredVram }
    $script:MeasuredVramAt = [datetime]::Now; $script:MeasuredVram = $null
    try {
        $s = Get-LastSessionReport
        $engineAt = [datetime]::MinValue
        try { $engineAt = (Get-Item -LiteralPath $script:CorePath -ErrorAction Stop).LastWriteTime } catch { }
        if ($null -ne $s -and $s.When -lt $engineAt) { $s = $null }  # played with an older VODKA: measure again next session
        if ($null -ne $s -and $s.CardMb -gt 0 -and $s.EstGb -gt 0) {
            $script:MeasuredVram = [pscustomobject]@{
                When = $s.When; CardMb = $s.CardMb; Texture = $(if ($s.Texture) { $s.Texture } else { 'full' })
                GapCost = [int][Math]::Round($s.CardMb / 1024.0 * 100 - $s.EstGb * 100)
                BudgetCost = $(if ($s.BudgetMb -gt 0) { [int][Math]::Round($s.BudgetMb / 1024.0 * 100) } else { 0 })
            }
        }
    } catch { }
    return $script:MeasuredVram
}

# the engine's trim order: the costliest optional features first; DLSS itself is never switched off.
$script:VramTrimOrder = @(@('neural_rendering','off','Neural Rendering'),@('ray_reconstruction','off','Ray Reconstruction'),@('frame_warp','off','Frame Warp'),@('frame_generation','off','Frame Generation'),@('upscaler_mode','performance','Mode DLSS Performance'),@('console','series-s','Profil Series S'))
$script:VramTrimUndo = @()
function Get-VramTrimPlan {
    $plan = New-Object 'System.Collections.Generic.List[object]'
    $override = @{}
    $fit = Get-VramFit $override
    foreach ($step in $script:VramTrimOrder) {
        if ($fit.Verdict -ne 'over') { break }
        $key = $step[0]
        if (-not $script:Controls.ContainsKey($key) -or -not $script:Controls[$key].IsEnabled) { continue }
        if (-not ($fit.Segments | Where-Object { $_.Id -eq $key })) { continue }
        $override[$key] = $step[1]
        [void]$plan.Add([pscustomobject]@{ Key=$key; To=$step[1]; Label=$step[2] })
        $fit = Get-VramFit $override
    }
    return [pscustomobject]@{ Steps=$plan; After=$fit }
}
function Invoke-VramTrim {
    $plan = Get-VramTrimPlan
    if ($plan.Steps.Count -eq 0) { return }
    $undo = @()
    foreach ($s in $plan.Steps) { $undo += ,@($s.Key,(Get-ComboValue $script:Controls[$s.Key])); Select-Combo $script:Controls[$s.Key] $s.To }
    $script:VramTrimUndo = $undo
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Ajusté pour tenir en VRAM : ' + (($plan.Steps | ForEach-Object { $_.Label }) -join ', ') + '. « Annuler l''ajustement » remet les valeurs d''avant. Rien n''est écrit avant « Appliquer ».' }
}
function Undo-VramTrim {
    foreach ($u in $script:VramTrimUndo) { if ($script:Controls.ContainsKey($u[0])) { Select-Combo $script:Controls[$u[0]] $u[1] } }
    $script:VramTrimUndo = @()
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Ajustement annulé : les valeurs d''avant sont de retour dans Nebula.' }
}
function Update-VramFit {
    if (-not $script:Controls.ContainsKey('vramFitBar')) { return }
    $f = Get-VramFit
    $color = switch ($f.Verdict) { 'over' { '#F87171' } 'tight' { '#FBBF24' } default { '#4ADE80' } }
    $word = switch ($f.Verdict) { 'over' { 'DÉPASSE' } 'tight' { 'JUSTE' } default { 'TIENT' } }
    $inv = [Globalization.CultureInfo]::GetCultureInfo('fr-FR')
    $script:Controls.vramFitText.Text = if ($f.Budget -gt 0) { [string]::Format($inv,'{0} • ≈ {1:0.00} Go estimés sur {2:0.00} Go utilisables • source : {3}',$word,$f.Estimate / 100.0,$f.Budget / 100.0,$f.Source) } else { 'Mémoire de la carte inconnue : pas d''estimation' }
    $script:Controls.vramFitText.Foreground = Brush $color
    $bar = $script:Controls.vramFitBar; $bar.Children.Clear(); $bar.ColumnDefinitions.Clear()
    $scale = [Math]::Max($f.Total,$f.Estimate); if ($scale -le 0) { $scale = 1 }
    $col = 0
    foreach ($s in $f.Segments) {
        $cd = New-Object System.Windows.Controls.ColumnDefinition; $cd.Width = [System.Windows.GridLength]::new([double]$s.Cost,[System.Windows.GridUnitType]::Star); [void]$bar.ColumnDefinitions.Add($cd)
        $cell = New-Object System.Windows.Controls.Border; $cell.CornerRadius = [System.Windows.CornerRadius]::new(2); $cell.Margin = [System.Windows.Thickness]::new(0,0,1,0)
        $shade = switch ($s.Kind) { 'base' { '73' } 'feature' { 'B3' } default { 'FF' } }
        $cell.Background = Brush ('#' + $shade + $color.Substring(1)); $cell.ToolTip = [string]::Format($inv,'{0} : {1:0.00} Go',$s.Label,$s.Cost / 100.0)
        [System.Windows.Controls.Grid]::SetColumn($cell,$col); [void]$bar.Children.Add($cell); $col++
    }
    if ($scale -gt $f.Estimate) {
        $cd = New-Object System.Windows.Controls.ColumnDefinition; $cd.Width = [System.Windows.GridLength]::new([double]($scale - $f.Estimate),[System.Windows.GridUnitType]::Star); [void]$bar.ColumnDefinitions.Add($cd)
        $free = New-Object System.Windows.Controls.Border; $free.CornerRadius = [System.Windows.CornerRadius]::new(2); $free.Background = Brush '#2A2522'; $free.ToolTip = 'Libre'
        [System.Windows.Controls.Grid]::SetColumn($free,$col); [void]$bar.Children.Add($free)
    }
    $mark = $script:Controls.vramFitMark; $mark.ColumnDefinitions.Clear(); $mark.Children.Clear()
    if ($f.Budget -gt 0) {
        $m1 = New-Object System.Windows.Controls.ColumnDefinition; $m1.Width = [System.Windows.GridLength]::new([double]$f.Budget,[System.Windows.GridUnitType]::Star)
        $m2 = New-Object System.Windows.Controls.ColumnDefinition; $m2.Width = [System.Windows.GridLength]::new([double][Math]::Max(1,$scale - $f.Budget),[System.Windows.GridUnitType]::Star)
        [void]$mark.ColumnDefinitions.Add($m1); [void]$mark.ColumnDefinitions.Add($m2)
        $line = New-Object System.Windows.Controls.Border; $line.BorderBrush = Brush '#F5F2EE'; $line.BorderThickness = [System.Windows.Thickness]::new(1,0,0,0); $line.ToolTip = 'Limite utilisable (88 %)'
        [System.Windows.Controls.Grid]::SetColumn($line,1); [void]$mark.Children.Add($line)
    }
    $script:Controls.vramFitLegend.Text = (($f.Segments | ForEach-Object { [string]::Format($inv,'{0} {1:0.00} Go',$_.Label,$_.Cost / 100.0) }) -join '   •   ')
    $plan = Get-VramTrimPlan
    $script:Controls.vramFitTrim.IsEnabled = $plan.Steps.Count -gt 0
    $script:Controls.vramFitUndo.IsEnabled = @($script:VramTrimUndo).Count -gt 0
    $script:Controls.vramFitHint.Text = if ($plan.Steps.Count -gt 0) { 'Ajuster couperait : ' + (($plan.Steps | ForEach-Object { $_.Label }) -join ', ') + [string]::Format($inv,' → ≈ {0:0.00} Go.',$plan.After.Estimate / 100.0) } elseif ($f.Verdict -eq 'tight') { 'Moins de 0,55 Go de marge : ça passe, mais un navigateur ou OBS ouvert peut faire déborder la carte.' } else { 'De la marge : rien à couper.' }
}

function Update-VramGuard {
    if (-not $script:Controls.ContainsKey('vramGuardText')) { return }
    try { Update-VramFit } catch { }
    try {
        $g = Get-VramGuard
        $script:Controls.vramGuardText.Text = $g.Summary
        $script:Controls.vramGuardText.Foreground = Brush $(switch($g.Level){'ÉLEVÉ'{'#FF9D8F'}'MOYEN'{'#FFD18D'}default{'#4ADE80'}})
        $script:Controls.vramGuardNotes.Text = if ($g.Notes.Count -gt 0) { '• ' + ($g.Notes -join [Environment]::NewLine + '• ') } else { 'Aucun facteur lourd sélectionné.' }
    } catch { }
    try { Update-MfgPanel } catch { }
    try { Update-Dlss5Card } catch { }
}
# Only seed graphics values when Nebula creates a brand-new config and no game settings file exists.
# Existing the engine/game configurations remain user-owned and are never rewritten during startup.
function Initialize-NewInstallGraphics {
    if (-not $script:ConfigIsNewInstall) { return }
    if (Test-Path -LiteralPath $script:SettingsPath) { return }
    $values = Get-GraphicsPresetValues -Preset 'Qualité'
    $script:Config.launch.resolution = [string]$values.resolution
    $script:Config.launch.subrenderWorkers = [int]$script:HardwareProfile.Workers
    $script:Config.launch.dlssPreset = [string]$script:HardwareProfile.DlssPreset
    $script:Config.launch.shaderPrepMode = 'balanced'
    $script:Config.launch.lazyPipelines = $false
    $script:Config.launch.rt = [string]$values.rt
    $picture = @{}
    foreach ($key in @($values.Keys)) {
        if ($script:VodkaPictureKeys.Contains($key) -or $script:VodkaUntestedKeys.Contains($key)) { $picture[$key] = [string]$values[$key] }
    }
    $picture.aim_vignette = 'off'
    Write-PictureIni $picture
    $script:Ini = Read-Ini $script:SettingsPath
    Save-Json $script:ConfigPath $script:Config
}

function Apply-GraphicsPreset([string]$Preset) {
    $values = Get-GraphicsPresetValues -Preset $Preset
    foreach ($key in $values.Keys) {
        if ($script:Controls.ContainsKey($key) -and $script:Controls[$key] -is [System.Windows.Controls.ComboBox]) {
            Select-Combo $script:Controls[$key] ([string]$values[$key])
        }
    }
    if (-not $values.Contains('frame_generation') -and $script:Controls.ContainsKey('frame_generation')) { Select-Combo $script:Controls.frame_generation 'off' }
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) {
        $g = Get-VramGuard
        $rtText = if ($values.rt -eq 'off') { 'ray tracing coupé' } else { 'ray tracing matériel' }
        $fgText = if ($values.frame_generation -eq '2x') { 'Frame Generation DLSS 2× (images affichées doublées, latence un peu plus élevée)' } else { 'Frame Generation désactivée' }
        $script:Controls.presetStatus.Text = "Profil $Preset sélectionné : $($values.resolution), $($values.upscaler) $($values.upscaler_mode), textures $($values.texture_detail), $rtText, $fgText, flou de mouvement / profondeur de champ / mirage coupés. Rendu interne ≈ $($g.RenderW)×$($g.RenderH). Rien n'est écrit avant « Appliquer »."
    }
}

function Reset-GraphicsControls {
    $defaults = [ordered]@{
        upscaler='default'; upscaler_mode='default'; upscaler_sharpening='default'; frame_generation='off'; reflex='default'
        rt='hardware'; reflection_quality='default'; texture_detail='default'; draw_scale='1.0'; crowd_density='1.0'
        upscaler_sharpener='default'; ray_reconstruction='default'; display_mode='default'; directional_shadow_quality='default'; local_shadow_quality='default'
        volumetrics_quality='default'; water_quality='default'; particle_quality='default'; lod_scale='default'; grass_lod='default'
        traffic_density='1.0'; frame_rate='default'; hdr='default'; motion_blur='default'; depth_of_field='default'
        vignette='default'; aim_vignette='default'; dark_edges='default'; heat_haze='default'
        first_person_fov='default'; panel_scale='default'; global_illumination_quality='default'; lighting_quality='default'
        mipBias='default'; vramReserveMb='0'; dsInput='auto'; neural_rendering='default'; neural_rendering_scale='default'; anisotropy='auto'; nrLook='nvidia'
    }
    foreach ($key in $defaults.Keys) {
        if ($script:Controls.ContainsKey($key) -and $script:Controls[$key] -is [System.Windows.Controls.ComboBox]) {
            Select-Combo $script:Controls[$key] ([string]$defaults[$key])
        }
    }
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Valeurs neutres sélectionnées dans Nebula; aucun fichier ne sera écrit avant « Appliquer au prochain lancement ».' }
}

function ToggleRow([string]$Key,[string]$Title,[string]$Hint,[bool]$Value) {
    $check = New-Object System.Windows.Controls.CheckBox; $check.IsChecked=$Value; $check.Margin=[System.Windows.Thickness]::new(0,8,0,8)
    $check.Foreground=Brush '#E1E9F1'; $check.FontSize=12; $check.Margin=[System.Windows.Thickness]::new(0,10,0,10)
    $body=New-Object System.Windows.Controls.StackPanel
    [void]$body.Children.Add((Txt $Title 12 '#E7EDF5' 'SemiBold')); [void]$body.Children.Add((Txt $Hint 10 '#8596A8'))
    $check.Content=$body; $script:Controls[$Key]=$check
    $check.Template = Get-EmberSwitchTemplate; $check.Cursor = [System.Windows.Input.Cursors]::Hand; $check.HorizontalContentAlignment = 'Stretch'
    return $check
}

function Header([string]$Tag,[string]$Title,[string]$Description) {
    if ($script:UiTheme -eq 'ember') { return (Header-Ember $Tag $Title $Description) }
    $s=New-Object System.Windows.Controls.StackPanel; $s.Margin=[System.Windows.Thickness]::new(0,0,0,20)
    $titleText = Txt-Display $Title 40; [void]$s.Children.Add($titleText)
    $d = Txt $Description 13.5 '#95A6B8'; $d.MaxWidth = 860; $d.HorizontalAlignment = 'Left'; $d.Margin=[System.Windows.Thickness]::new(0,4,0,0); [void]$s.Children.Add($d)
    return $s
}

# Light mode for small PCs: chosen automatically, never stored in the settings. It drops the glow effects,
# page transitions, the mouse parallax and the 3D tilt; every page and button stays the same.
function Test-LightUi {
    if ($env:NEBULA_LIGHT_UI -eq '1') { return 'forcé (NEBULA_LIGHT_UI=1)' }
    if ($env:NEBULA_LIGHT_UI -eq '0') { return $null }
    try { if (([System.Windows.Media.RenderCapability]::Tier -shr 16) -lt 2) { return 'pas d''accélération graphique complète pour WPF' } } catch { }
    $hw = $script:HardwareProfile
    if ($null -ne $hw) {
        if ([double]$hw.RamGb -gt 0 -and [double]$hw.RamGb -lt 12) { return ('{0} Go de RAM' -f [Math]::Round([double]$hw.RamGb)) }
        if ([int]$hw.LogicalProcessors -gt 0 -and [int]$hw.LogicalProcessors -le 4) { return ('{0} threads processeur' -f [int]$hw.LogicalProcessors) }
    }
    try { if (-not [System.Windows.SystemParameters]::ClientAreaAnimation) { return 'animations Windows désactivées' } } catch { }
    return $null
}
function Remove-HeavyEffects($Root) {
    if (-not $script:LightUi -or $null -eq $Root) { return }
    $queue = New-Object System.Collections.Generic.Queue[System.Windows.DependencyObject]
    $queue.Enqueue($Root)
    while ($queue.Count -gt 0) {
        $node = $queue.Dequeue()
        if ($node -is [System.Windows.UIElement] -and $null -ne $node.Effect) { $node.Effect = $null }
        $count = 0; try { $count = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($node) } catch { }
        for ($i = 0; $i -lt $count; $i++) { $queue.Enqueue([System.Windows.Media.VisualTreeHelper]::GetChild($node,$i)) }
    }
}

# The scroll bar lies over the page instead of taking a column of its own (home picture, edge to edge).
function Get-OverlayScrollTemplate {
    if ($null -eq $script:OverlayScroll) {
        $script:OverlayScroll=[System.Windows.Markup.XamlReader]::Parse('<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="{x:Type ScrollViewer}"><Grid><ScrollContentPresenter x:Name="PART_ScrollContentPresenter" Margin="{TemplateBinding Padding}" CanContentScroll="{TemplateBinding CanContentScroll}"/><ScrollBar x:Name="PART_VerticalScrollBar" HorizontalAlignment="Right" Margin="0,50,0,0" Maximum="{TemplateBinding ScrollableHeight}" ViewportSize="{TemplateBinding ViewportHeight}" Value="{Binding VerticalOffset, Mode=OneWay, RelativeSource={RelativeSource TemplatedParent}}" Visibility="{TemplateBinding ComputedVerticalScrollBarVisibility}"/></Grid></ControlTemplate>')
    }
    return $script:OverlayScroll
}
$script:NavTints = @{ home='#A98CFF'; engines='#4FD8E8'; graphics='#FF8AC6'; saves='#7BE0A3'; mods='#FFC46B'; tools='#8FB4FF' }
function Set-Page([string]$Name) {
    foreach($key in $script:NavButtons.Keys) {
        $active = $key -eq $Name
        $nb = $script:NavButtons[$key]
        $accent = $(if ($script:UiTheme -eq 'ember') { Get-UiColor '#FB923C' } else { [System.Windows.Media.ColorConverter]::ConvertFromString($script:NavTints[$key]) })
        if ($active) {
            $lit = [System.Windows.Media.LinearGradientBrush]::new([System.Windows.Media.Color]::FromArgb(92,$accent.R,$accent.G,$accent.B),[System.Windows.Media.Color]::FromArgb(14,$accent.R,$accent.G,$accent.B),[System.Windows.Point]::new(0,0),[System.Windows.Point]::new(1,0))
            $lit.Freeze(); $nb.Background = $lit
            $nb.BorderBrush = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(70,$accent.R,$accent.G,$accent.B))
        } else { $nb.Background = [System.Windows.Media.Brushes]::Transparent; $nb.BorderBrush = [System.Windows.Media.Brushes]::Transparent }
        $nb.Foreground = [System.Windows.Media.SolidColorBrush]::new($(if ($active) { Get-UiColor '#FFFFFF' } else { Get-UiColor '#C9C6D8' }))
        $nb.Effect = $null
        if ($nb.Content -is [System.Windows.Controls.Panel]) {
            $nb.Content.Children[0].Background = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb($(if ($active) { 255 } else { 40 }),$accent.R,$accent.G,$accent.B))
            $nb.Content.Children[0].Child.Foreground = $(if ($active) { [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(12,10,22)) } else { [System.Windows.Media.SolidColorBrush]::new($accent) })
        }
    }
    $root = New-Object System.Windows.Controls.StackPanel
    $scroll = New-Object System.Windows.Controls.ScrollViewer; $scroll.VerticalScrollBarVisibility='Auto'; $scroll.Padding=[System.Windows.Thickness]::new(30,6,14,20); $scroll.Content=$root
    # The home picture runs edge to edge, behind the title bar; every other page starts under it.
    $wide=$Name -eq 'home'; $script:HeroHost=$null
    # One picture at a time: the banner's on the home page, a dimmed one behind the others.
    if ($script:UiTheme -ne 'ember') { $behind=$script:Window.FindName('HeroArt'); if ($null -ne $behind) { $behind.Opacity=$(if ($wide) { 0.0 } else { 0.28 }) } }
    if ($wide) {
        $scroll.Content=$null
        $outer=New-Object System.Windows.Controls.StackPanel; $script:HeroHost=New-Object System.Windows.Controls.Grid
        $root.Margin=[System.Windows.Thickness]::new(30,0,16,20); [void]$outer.Children.Add($script:HeroHost); [void]$outer.Children.Add($root)
        $scroll.Padding=[System.Windows.Thickness]::new(0); $scroll.Template=Get-OverlayScrollTemplate; $scroll.Content=$outer
        # Once the page moves, the title bar gets a backing so its text stays readable.
        $scroll.Add_ScrollChanged({ param($s,$e) if ($script:CurrentPage -eq 'home') { $script:Window.FindName('HeaderDrag').Background=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb([byte][Math]::Max(1,[Math]::Min(238,$s.VerticalOffset*3)),10,10,13)) } })
    }
    [System.Windows.Controls.Grid]::SetRow($script:PageHost,$(if ($wide) { 0 } else { 1 })); [System.Windows.Controls.Grid]::SetRowSpan($script:PageHost,$(if ($wide) { 2 } else { 1 }))
    $script:Window.FindName('HeaderDrag').Background=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(1,0,0,0))
    $sideHost=$script:Window.FindName('SidePlay'); if ($null -ne $sideHost) { $sideHost.Visibility=$(if ($wide) { 'Collapsed' } else { 'Visible' }) }
    $script:Stack=$root; $script:PageHost.Content=$scroll
    Stop-HwMonitor
    if ($script:LightUi) {
        [void]$script:Window.Dispatcher.BeginInvoke([Action]{ Remove-HeavyEffects $script:Window },[System.Windows.Threading.DispatcherPriority]::Loaded)
    } else {
        $fade=New-Object System.Windows.Media.Animation.DoubleAnimation; $fade.From=0.0; $fade.To=1.0; $fade.Duration=[System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(220))
        $fade.EasingFunction=New-Object System.Windows.Media.Animation.QuadraticEase
        $scroll.BeginAnimation([System.Windows.UIElement]::OpacityProperty,$fade)
        $slide = New-Object System.Windows.Media.TranslateTransform 0,16; $scroll.RenderTransform = $slide
        $rise = New-Object System.Windows.Media.Animation.DoubleAnimation 16.0,0.0,([System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(280)))
        $riseEase = New-Object System.Windows.Media.Animation.CubicEase; $riseEase.EasingMode = 'EaseOut'; $rise.EasingFunction = $riseEase
        $slide.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty,$rise)
    }
    $script:MfgUi = $null; $script:Dlss5Ui = $null
    $script:CurrentPage = $Name
    switch($Name) { 'home' { Page-Home } 'engines' { Page-Engines } 'graphics' { Page-Graphics } 'saves' { Page-Saves } 'mods' { Page-Mods } 'tools' { Page-Tools } }
}

function New-CinematicBackdrop($Session) {
    $layout=New-Object System.Windows.Controls.Grid
    $layout.ClipToBounds=$true
    $background=New-Object System.Windows.Controls.Border
    $gradient=New-Object System.Windows.Media.LinearGradientBrush
    $gradient.StartPoint=[System.Windows.Point]::new(0,0); $gradient.EndPoint=[System.Windows.Point]::new(1,1)
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new((Brush '#101722').Color,0)) | Out-Null
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new((Brush '#1B2032').Color,.58)) | Out-Null
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new((Brush '#151B2A').Color,1)) | Out-Null
    $background.Background=$gradient
    [void]$layout.Children.Add($background)

    $heroImage=New-Object System.Windows.Controls.Image
    $heroImage.Source=$script:Window.FindName('HeroArt').Source
    $heroImage.Stretch=[System.Windows.Media.Stretch]::UniformToFill
    $heroImage.Opacity=.92
    $heroImage.HorizontalAlignment='Right'; $heroImage.VerticalAlignment='Top'
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($heroImage,[System.Windows.Media.BitmapScalingMode]::HighQuality)
    # Slow drift of the illustration: one cached bitmap scaled by the GPU, no redraw of the page.
    $heroImage.CacheMode=New-Object System.Windows.Media.BitmapCache
    $zoom=New-Object System.Windows.Media.ScaleTransform 1.0,1.0; $heroImage.RenderTransformOrigin=[System.Windows.Point]::new(0.7,0.3)
    # Depth: the banner art also follows the mouse (Initialize-Parallax), on top of its slow drift. 1.08 keeps the edges hidden.
    $heroGroup=New-Object System.Windows.Media.TransformGroup; $heroBase=New-Object System.Windows.Media.ScaleTransform 1.08,1.08
    $script:BannerShift=New-Object System.Windows.Media.TranslateTransform
    [void]$heroGroup.Children.Add($heroBase); [void]$heroGroup.Children.Add($zoom); [void]$heroGroup.Children.Add($script:BannerShift); $heroImage.RenderTransform=$heroGroup
    $drift=New-Object System.Windows.Media.Animation.DoubleAnimation; $drift.From=1.0; $drift.To=1.06; $drift.Duration=[System.Windows.Duration]::new([TimeSpan]::FromSeconds(28)); $drift.AutoReverse=$true; $drift.RepeatBehavior=[System.Windows.Media.Animation.RepeatBehavior]::Forever
    $drift.EasingFunction=New-Object System.Windows.Media.Animation.SineEase
    # No endless drift in 1.17.2: it kept the GPU redrawing the home page (~3.5 % of an RTX 4060 measured). The mouse parallax moves the art instead.
    [void]$layout.Children.Add($heroImage)

    $script:PlanetShift=$null

    $shade=New-Object System.Windows.Controls.Border
    $shadeBrush=New-Object System.Windows.Media.LinearGradientBrush; $shadeBrush.StartPoint=[System.Windows.Point]::new(0,0); $shadeBrush.EndPoint=[System.Windows.Point]::new(1,0)
    [void]$shadeBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new((ThemeColor @(215,8,7,17)),0))
    [void]$shadeBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new((ThemeColor @(120,8,7,17)),0.38))
    [void]$shadeBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new((ThemeColor @(0,8,7,17)),0.62))
    $shade.Background=$shadeBrush
    [void]$layout.Children.Add($shade)
    # The picture melts into the page: no box, no edge.
    $melt=New-Object System.Windows.Media.LinearGradientBrush; $melt.MappingMode='Absolute'; $melt.StartPoint=[System.Windows.Point]::new(0,0); $melt.EndPoint=[System.Windows.Point]::new(0,$script:HeroHost.Height)
    foreach ($stop in @(@(255,0.0),@(255,0.50),@(96,0.78),@(26,0.92),@(0,1.0))) { [void]$melt.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb($stop[0],0,0,0),$stop[1])) }
    $melt.Freeze(); $layout.OpacityMask=$melt

    $copy=New-Object System.Windows.Controls.StackPanel
    $copy.Margin=[System.Windows.Thickness]::new(30,0,20,$(if ($null -ne $Session) { 164 } else { 56 }))
    $copy.Width=600; $copy.HorizontalAlignment='Left'; $copy.VerticalAlignment='Bottom'
    $title=Txt-Display "Vice City`nt'attend." 76; $title.LineHeight=78; $title.LineStackingStrategy='BlockLineHeight'; [void]$copy.Children.Add($title)
    $profileLabel = if ($script:HardwareProfile.IsTarget3070Profile) { 'Profil RTX 3070 net et stable disponible' } elseif ($script:HardwareProfile.IsRadeonRdna2Plus -and $script:HardwareProfile.SupportsRadeonCore) { 'Profil FSR expérimental disponible' } elseif ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasDlss) { 'DLSS disponible' } else { 'Profil manuel, ' + [string]$script:HardwareProfile.Resolution }
    $facts=Txt (([string]$script:HardwareProfile.GpuName).Replace('NVIDIA ','') + '  ·  ' + [string]$script:HardwareProfile.VramGb + ' Go de VRAM  ·  ' + $profileLabel) 14 '#D8E0E9'; $facts.Margin=[System.Windows.Thickness]::new(0,10,0,0); [void]$copy.Children.Add($facts)
    $row=New-Object System.Windows.Controls.StackPanel; $row.Orientation='Horizontal'; $row.Margin=[System.Windows.Thickness]::new(0,22,0,0)
    $play=Button 'Jouer' { Start-GameDirect } $true; $play.FontSize=17; $play.Padding=[System.Windows.Thickness]::new(52,15,52,15); $play.Margin=[System.Windows.Thickness]::new(0,0,10,0); [void]$row.Children.Add($play)
    $other=Button 'Voir le moteur' { Set-Page 'engines' }; $other.FontSize=14; $other.Padding=[System.Windows.Thickness]::new(22,14,22,14); $other.Margin=[System.Windows.Thickness]::new(0); [void]$row.Children.Add($other)
    [void]$copy.Children.Add($row)
    $stage=New-Object System.Windows.Controls.Grid; [void]$stage.Children.Add($layout); [void]$stage.Children.Add($copy)
    if ($null -ne $Session) {
        $fig=New-Object System.Windows.Controls.StackPanel; $fig.VerticalAlignment='Bottom'; $fig.Margin=[System.Windows.Thickness]::new(30,0,30,14)
        $line=New-Hairline 0 14; $line.Margin=[System.Windows.Thickness]::new(0,0,0,14); [void]$fig.Children.Add($line)
        [void]$fig.Children.Add((Txt ('Ta dernière partie, ' + $Session.When.ToString('dd/MM à HH:mm')) 13 '#C9CFDA'))
        $fg4=New-Object System.Windows.Controls.Primitives.UniformGrid; $fg4.Columns=4; $fg4.Margin=[System.Windows.Thickness]::new(0,4,0,0)
        [void]$fg4.Children.Add((New-Figure ([string][int]$Session.AvgFps) 'FPS' 'en moyenne, avant Frame Generation'))
        [void]$fg4.Children.Add((New-Figure ([string][int]$Session.LowFps) 'FPS' 'au plus bas' $(if ($Session.LowFps -lt 15) { '#FBBF24' } else { '#F5F4FA' })))
        [void]$fg4.Children.Add((New-Figure ([string]$Session.Hitches) '' 'saccades notées' $(if ($Session.Hitches -ge 50) { '#FBBF24' } else { '#F5F4FA' })))
        $vr=$(if ($Session.BudgetMb -gt 0) { ('{0:0.0}' -f ($Session.CardMb/1024)) } else { '–' }); $vb=$(if ($Session.BudgetMb -gt 0) { ('/ {0:0.0} Go' -f ($Session.BudgetMb/1024)) } else { '' })
        [void]$fg4.Children.Add((New-Figure $vr $vb 'mémoire vidéo au maximum'))
        [void]$fig.Children.Add($fg4); [void]$stage.Children.Add($fig)
    }
    return $stage
}

function Add-Tilt3D([System.Windows.FrameworkElement]$Element, [double]$Degrees = 2.5, [System.Windows.Controls.Panel]$LightHost = $null) {
    if ($script:LightUi) { return }
    # Reactive 3D feel: the card leans toward the cursor (skew + slight zoom) and, when a host is given,
    # a soft light follows it. Work happens only while the mouse moves over it; no endless animation.
    $skew = New-Object System.Windows.Media.SkewTransform
    $zoom = New-Object System.Windows.Media.ScaleTransform 1.0,1.0
    $group = New-Object System.Windows.Media.TransformGroup
    [void]$group.Children.Add($skew); [void]$group.Children.Add($zoom)
    $Element.RenderTransformOrigin = [System.Windows.Point]::new(0.5,0.5)
    $Element.RenderTransform = $group
    $light = $null
    if ($null -ne $LightHost) {
        $brush = New-Object System.Windows.Media.RadialGradientBrush
        $brush.RadiusX = 0.35; $brush.RadiusY = 0.6
        [void]$brush.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(70,255,180,110),0))
        [void]$brush.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(0,255,180,110),1))
        $light = New-Object System.Windows.Controls.Border
        $light.Background = $brush; $light.IsHitTestVisible = $false; $light.Opacity = 0
        [System.Windows.Controls.Grid]::SetColumnSpan($light,8); [System.Windows.Controls.Grid]::SetRowSpan($light,8)
        [void]$LightHost.Children.Add($light)
    }
    $state = @{ Skew=$skew; Zoom=$zoom; Light=$light; Deg=$Degrees; Last=[DateTime]::MinValue }
    $Element.Add_MouseMove({
        param($s,$e)
        $now = [DateTime]::UtcNow
        if (($now - $state.Last).TotalMilliseconds -lt 16) { return }   # at most one update per frame
        $state.Last = $now
        $w = [Math]::Max(1.0,$s.ActualWidth); $h = [Math]::Max(1.0,$s.ActualHeight)
        $p = $e.GetPosition($s); $nx = ($p.X / $w) * 2 - 1; $ny = ($p.Y / $h) * 2 - 1
        foreach ($pr in @(@($state.Skew,[System.Windows.Media.SkewTransform]::AngleXProperty),@($state.Skew,[System.Windows.Media.SkewTransform]::AngleYProperty),@($state.Zoom,[System.Windows.Media.ScaleTransform]::ScaleXProperty),@($state.Zoom,[System.Windows.Media.ScaleTransform]::ScaleYProperty))) { $pr[0].BeginAnimation($pr[1],$null) }
        $state.Skew.AngleX = -$nx * $state.Deg * 0.6; $state.Skew.AngleY = $ny * $state.Deg * 0.35
        $state.Zoom.ScaleX = 1.012; $state.Zoom.ScaleY = 1.012
        if ($null -ne $state.Light) { $state.Light.Opacity = 1; $state.Light.Background.Center = [System.Windows.Point]::new($p.X / $w, $p.Y / $h); $state.Light.Background.GradientOrigin = $state.Light.Background.Center }
    }.GetNewClosure())
    $Element.Add_MouseLeave({
        param($s,$e)
        $back = { param($target,$prop,$to) $a = New-Object System.Windows.Media.Animation.DoubleAnimation; $a.To = $to; $a.Duration = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(260)); $a.EasingFunction = New-Object System.Windows.Media.Animation.CubicEase; $target.BeginAnimation($prop,$a) }
        & $back $state.Skew ([System.Windows.Media.SkewTransform]::AngleXProperty) 0
        & $back $state.Skew ([System.Windows.Media.SkewTransform]::AngleYProperty) 0
        & $back $state.Zoom ([System.Windows.Media.ScaleTransform]::ScaleXProperty) 1
        & $back $state.Zoom ([System.Windows.Media.ScaleTransform]::ScaleYProperty) 1
        if ($null -ne $state.Light) { & $back $state.Light ([System.Windows.UIElement]::OpacityProperty) 0 }
    }.GetNewClosure())
}

function New-EngineCard([string]$Title,[string]$Version,[string]$Tone,[string]$State,[string]$StateTone,[string]$Text,[array]$Buttons) {
    $b=New-Object System.Windows.Controls.Border; $b.Margin=[System.Windows.Thickness]::new(0,0,14,14); $b.Padding=[System.Windows.Thickness]::new(22,20,22,14); $b.CornerRadius=[System.Windows.CornerRadius]::new(16)
    $b.Background=New-CardFill $Tone 46 10
    $dock=New-Object System.Windows.Controls.DockPanel
    $w=New-Object System.Windows.Controls.WrapPanel; $w.Margin=[System.Windows.Thickness]::new(0,16,0,0); foreach($x in $Buttons){ [void]$w.Children.Add($x) }
    [System.Windows.Controls.DockPanel]::SetDock($w,'Bottom'); [void]$dock.Children.Add($w)
    $v=New-Object System.Windows.Controls.StackPanel
    $head=New-Object System.Windows.Controls.DockPanel; $chip=New-Chip $State $StateTone; $chip.VerticalAlignment='Top'; $chip.Margin=[System.Windows.Thickness]::new(10,4,0,0); [System.Windows.Controls.DockPanel]::SetDock($chip,'Right'); [void]$head.Children.Add($chip)
    $names=New-Object System.Windows.Controls.StackPanel; $n=New-Object System.Windows.Controls.TextBlock; $n.Text=$Title; $n.FontSize=30; $n.FontWeight=[System.Windows.FontWeights]::Light; $n.Foreground=[System.Windows.Media.Brushes]::White; $n.FontFamily=[System.Windows.Media.FontFamily]::new('Segoe UI Variable Display, Segoe UI')
    [void]$names.Children.Add($n); [void]$names.Children.Add((Txt ('Version ' + $Version) 12 '#A0ADBF')); [void]$head.Children.Add($names); [void]$v.Children.Add($head)
    $d=Txt $Text 13 '#D8E0E9'; $d.Margin=[System.Windows.Thickness]::new(0,12,0,0); [void]$v.Children.Add($d)
    [void]$dock.Children.Add($v); $b.Child=$dock; return $b
}
# What Nebula Engine is made of, as one picture: the planet in the middle, what each public build gives around it.
# A still drawing (no endless animation); it shrinks with the window.
function New-EngineOrbit {
    $w=1040; $h=520; $cx=520; $cy=258
    $canvas=New-Object System.Windows.Controls.Canvas; $canvas.Width=$w; $canvas.Height=$h
    $put={ param($el,[double]$x,[double]$y) [System.Windows.Controls.Canvas]::SetLeft($el,$x); [System.Windows.Controls.Canvas]::SetTop($el,$y); [void]$canvas.Children.Add($el) }
    $halo=New-Object System.Windows.Shapes.Ellipse; $halo.Width=560; $halo.Height=460
    $halo.Fill=[System.Windows.Media.RadialGradientBrush]::new((ThemeColor @(92,139,108,255)),(ThemeColor @(0,139,108,255))); & $put $halo ($cx-280) ($cy-230)
    $tilt=-16.0
    foreach ($o in @(@(176,70,70),@(222,104,46),@(262,146,28))) {
        $ring=New-Object System.Windows.Shapes.Ellipse; $ring.Width=2*$o[0]; $ring.Height=2*$o[1]; $ring.StrokeThickness=1.2
        $ring.Stroke=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb($o[2],220,212,255))
        $ring.RenderTransformOrigin=[System.Windows.Point]::new(0.5,0.5); $ring.RenderTransform=New-Object System.Windows.Media.RotateTransform $tilt; & $put $ring ($cx-$o[0]) ($cy-$o[1])
    }
    if ($null -ne $script:Emblem) {
        $planet=New-Object System.Windows.Controls.Image; $planet.Source=$script:Emblem; $planet.Width=270; $planet.Height=270
        [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($planet,[System.Windows.Media.BitmapScalingMode]::HighQuality); & $put $planet ($cx-135) ($cy-135)
    }
    # name, colour, title, text, side (-1 left, 1 right), row, ring (half width, half height), angle on the ring
    $parts = @(
        @('Nebula','#C4B0FF','Compteur et panneau','Le compteur F9 et le panneau F10, dessinés par Nebula.',-1,0,262,146,244),
        @('larp-more-better','#38BDF8','Fluidité, cheveux, reflets','Le travail du processeur mieux réparti, le rendu des cheveux et le mode Ray Reconstruction, au choix.',-1,1,222,104,204),
        @('Nebula','#34D399','Protections','Ray tracing réglé pour les RTX 20, 30 et 40, mémoire des shaders surveillée.',-1,2,262,146,150),
        @('Tequila','#A879FF','Le socle','Moins de saccades et de mémoire vidéo, 50 shaders écrits à la main.',1,0,262,146,322),
        @('larp','#F472B6','Le cœur graphique','La base ouverte sur laquelle tous ces moteurs sont construits.',1,1,222,104,18),
        @('Nebula','#FBBF24','Anti-crash','Une donnée 3D disparue est ignorée au lieu de fermer le jeu.',1,2,262,146,62)
    )
    if ([string]$script:EngineName -notin @('Nebula Engine',$script:MainEngineName)) { $parts = @(
        @('Nebula','#C4B0FF','Anti-crash','Une donnée 3D disparue est ignorée au lieu de fermer le jeu.',1,0,262,146,322),
        @('Nebula','#34D399','Protections','Ray tracing réglé pour les RTX 20, 30 et 40, textures suivies en conduite.',1,2,262,146,62)
    ) }
    elseif ([string]$script:VodkaVersion -notlike '1.*') { $parts = @($parts | Where-Object { $_[2] -ne 'Compteur et panneau' }) }
    foreach ($c in $parts) {
        $ang=$c[8]*[Math]::PI/180; $t=$tilt*[Math]::PI/180; $ex=$c[6]*[Math]::Cos($ang); $ey=$c[7]*[Math]::Sin($ang)
        $dx=$cx+$ex*[Math]::Cos($t)-$ey*[Math]::Sin($t); $dy=$cy+$ex*[Math]::Sin($t)+$ey*[Math]::Cos($t)
        $tone=Get-UiColor $c[1]; $top=26+$c[5]*166; $left=$c[4] -lt 0; $edge=$(if ($left) { 236 } else { $w-236 })
        $wire=New-Object System.Windows.Shapes.Polyline; $wire.StrokeThickness=1
        foreach ($pt in @(@($edge,($top+11)),@($(if ($left) { [Math]::Min($edge+26,$dx) } else { [Math]::Max($edge-26,$dx) }),($top+11)),@($dx,$dy))) { $wire.Points.Add([System.Windows.Point]::new($pt[0],$pt[1])) }
        $wire.Stroke=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(88,$tone.R,$tone.G,$tone.B)); & $put $wire 0 0
        $aura=New-Object System.Windows.Shapes.Ellipse; $aura.Width=44; $aura.Height=44; $aura.Fill=[System.Windows.Media.RadialGradientBrush]::new([System.Windows.Media.Color]::FromArgb(130,$tone.R,$tone.G,$tone.B),[System.Windows.Media.Color]::FromArgb(0,$tone.R,$tone.G,$tone.B)); & $put $aura ($dx-22) ($dy-22)
        $dot=New-Object System.Windows.Shapes.Ellipse; $dot.Width=13; $dot.Height=13; $dot.Fill=[System.Windows.Media.SolidColorBrush]::new($tone); & $put $dot ($dx-6.5) ($dy-6.5)
        $label=New-Object System.Windows.Controls.StackPanel; $label.Width=226
        $n=Txt $c[0] 13 '#FFFFFF' 'SemiBold'; $n.Foreground=[System.Windows.Media.SolidColorBrush]::new($tone); $big=Txt-Display $c[2] 21; $d=Txt $c[3] 12.5 '#A0ADBF'; $d.TextWrapping='Wrap'
        foreach ($x in @($n,$big,$d)) { if ($left) { $x.TextAlignment='Right' }; [void]$label.Children.Add($x) }
        & $put $label $(if ($left) { 0 } else { $w-226 }) $top
    }
    $view=New-Object System.Windows.Controls.Viewbox; $view.StretchDirection='DownOnly'; $view.Child=$canvas; $view.Margin=[System.Windows.Thickness]::new(0,18,14,10); return $view
}
function Page-Engines {
    $top=New-Object System.Windows.Controls.DockPanel; $top.Margin=[System.Windows.Thickness]::new(0,0,14,0)
    $acts=New-Object System.Windows.Controls.StackPanel; $acts.Orientation='Horizontal'; $acts.VerticalAlignment='Center'
    [void]$acts.Children.Add((Button 'Réglages' { Set-Page 'graphics' })); [System.Windows.Controls.DockPanel]::SetDock($acts,'Right'); [void]$top.Children.Add($acts)
    $names=New-Object System.Windows.Controls.StackPanel; [void]$names.Children.Add((Txt-Display 'Moteurs' 44))
    [void]$names.Children.Add((Txt ($(if (Test-EnginePresent) { 'En service : ' + $script:EngineName + ' ' + [string]$script:VodkaVersion + '. ' } else { '' }) + 'Tes réglages, tes mods et tes sauvegardes ne changent pas quand il est mis à jour.') 14 '#A0ADBF'))
    [void]$top.Children.Add($names); [void]$script:Stack.Children.Add($top)
    if (-not (Test-EnginePresent)) { [void]$script:Stack.Children.Add((New-EngineMissingCard)); return }
    $picker = New-EnginePicker; if ($null -ne $picker) { [void]$script:Stack.Children.Add($picker) }
    $inside = Txt ('Ce que contient ' + $script:EngineName) 15 '#E5EDF5' 'SemiBold'; $inside.Margin = [System.Windows.Thickness]::new(0,26,0,0); [void]$script:Stack.Children.Add($inside)
    [void]$script:Stack.Children.Add((New-EngineOrbit))
}

# A thin headline (hero, page titles, large figures).
function Txt-Display([string]$Text,[double]$Size,[string]$Color='#F5F4FA') {
    $t=Txt $Text $Size $Color; $t.FontSize=$Size; $t.FontFamily=[System.Windows.Media.FontFamily]::new('Segoe UI Variable Display, Segoe UI'); $t.FontWeight=$(if ($Size -ge 60) { [System.Windows.FontWeights]::Bold } else { [System.Windows.FontWeights]::SemiBold })
    return $t
}
# One figure of the last session: a large thin number over its caption.
function New-Figure([string]$Value,[string]$Unit,[string]$Caption,[string]$Tone='#F5F4FA') {
    $s=New-Object System.Windows.Controls.StackPanel; $s.Margin=[System.Windows.Thickness]::new(0,0,18,0)
    $row=New-Object System.Windows.Controls.StackPanel; $row.Orientation='Horizontal'
    $n=Txt-Display $Value 40; $n.Foreground=[System.Windows.Media.SolidColorBrush]::new((Get-UiColor $Tone)); [void]$row.Children.Add($n)
    if ($Unit) { $u=Txt $Unit 13 '#A0ADBF'; $u.VerticalAlignment='Bottom'; $u.Margin=[System.Windows.Thickness]::new(6,0,0,8); [void]$row.Children.Add($u) }
    [void]$s.Children.Add($row); [void]$s.Children.Add((Txt $Caption 12 '#A0ADBF')); return $s
}
# WPF draws its list and text boxes with square corners: round the outer border once it exists.
function Set-RoundBox($Control,[double]$Radius=12) {
    $st=New-Object System.Windows.Style ([System.Windows.Controls.Border]); [void]$st.Setters.Add((New-Object System.Windows.Setter ([System.Windows.Controls.Border]::CornerRadiusProperty),([System.Windows.CornerRadius]::new($Radius))))
    $Control.Resources.Add([System.Windows.Controls.Border],$st)
}
function New-Hairline([double]$Top=26,[double]$Bottom=22) {
    $l=New-Object System.Windows.Controls.Border; $l.Height=1; $l.Margin=[System.Windows.Thickness]::new(0,$Top,14,$Bottom); $l.Background=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(22,255,255,255)); return $l
}

# Programs that keep the processor busy beside the game. Read only, in the background: Nebula never closes one.
function Get-CpuHogText($Hog) {
    $what=$(if ($Hog.Name -match '(?i)xmrig|nbminer|t-rex|phoenixminer|lolminer|cpuminer|ethminer') { ' (un mineur de cryptomonnaie : si ce n''est pas toi qui l''as installé, fais une analyse avec Sécurité Windows)' } else { '' })
    return ($Hog.Name + ' utilise ' + $Hog.Percent + ' % du processeur' + $what)
}
function Show-CpuHogs {
    if ($null -eq $script:HogHost) { return }
    $script:HogHost.Children.Clear()
    if (@($script:CpuHogs).Count -eq 0) { return }
    $p=Panel 18 '#FBBF24'; $s=New-Object System.Windows.Controls.StackPanel
    [void]$s.Children.Add((Txt 'Un autre programme ralentit ton PC' 15 '#FBBF24' 'Bold'))
    [void]$s.Children.Add((Txt ((@($script:CpuHogs | ForEach-Object { Get-CpuHogText $_ }) -join [Environment]::NewLine)) 13 '#F3F6FA'))
    $d=Txt 'Le jeu a besoin de ton processeur : ça donne des freezes et moins d''images par seconde. Ferme ce programme avant de jouer.' 12 '#A0ADBF'; $d.Margin=[System.Windows.Thickness]::new(0,4,0,0); [void]$s.Children.Add($d)
    $b=Button 'Ouvrir le Gestionnaire des tâches' { Start-Process 'taskmgr.exe' }; $b.Margin=[System.Windows.Thickness]::new(0,12,0,0); [void]$s.Children.Add($b)
    $p.Child=$s; [void]$script:HogHost.Children.Add($p)
}
function Start-CpuHogCheck {
    if ($null -ne $script:HogJob -or ((Get-Date) - $script:HogAt).TotalSeconds -lt 60) { return }
    $script:HogAt=Get-Date
    $ps=[PowerShell]::Create()
    [void]$ps.AddScript({
        $cores=[Environment]::ProcessorCount; $seen=@{}
        # Two looks: a short burst (a page opening) is not a program that stays busy.
        foreach ($i in 1..2) {
            $now=@{}
            Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -ErrorAction Stop | Where-Object { $_.IDProcess -gt 4 -and $_.Name -notmatch '^(_Total|Idle|vodka|gta|game_scarlett|NebulaLauncher|powershell|WmiPrvSE|System|Registry|dwm|MsMpEng)' } | ForEach-Object { $n=$_.Name -replace '#\d+$',''; $now[$n]=[double]$now[$n] + [double]$_.PercentProcessorTime / $cores }
            foreach ($n in $now.Keys) { if ($i -eq 1) { $seen[$n]=$now[$n] } elseif ($seen.ContainsKey($n)) { $seen[$n]=[Math]::Min($seen[$n],$now[$n]) } }
            if ($i -eq 1) { Start-Sleep -Seconds 3 }
        }
        foreach ($n in $seen.Keys) { if ($now.ContainsKey($n) -and $seen[$n] -ge 15) { [pscustomobject]@{ Name=$n; Percent=[int]$seen[$n] } } }
    })
    $script:HogJob=[pscustomobject]@{ Shell=$ps; Handle=$ps.BeginInvoke() }
    $script:HogTimer=New-Object System.Windows.Threading.DispatcherTimer; $script:HogTimer.Interval=[TimeSpan]::FromSeconds(1)
    $script:HogTimer.Add_Tick({
        $job=$script:HogJob
        if ($null -eq $job -or -not $job.Handle.IsCompleted) { return }
        $script:HogTimer.Stop(); $script:HogJob=$null
        try { $script:CpuHogs=@($job.Shell.EndInvoke($job.Handle) | Where-Object { $_ } | Sort-Object Percent -Descending | Select-Object -First 3); if ($script:CurrentPage -eq 'home') { Show-CpuHogs } }
        catch { Write-NebulaLog ('Lecture du processeur impossible : ' + $_.Exception.Message) }
        finally { $job.Shell.Dispose() }
    })
    $script:HogTimer.Start()
}
$script:CpuHogs=@(); $script:HogJob=$null; $script:HogAt=[DateTime]::MinValue; $script:HogHost=$null

# The update the program around this window found (NebulaLauncherHost.cs, ServeUpdate): it writes offer.txt, this page
# answers with "yes", it downloads and says how far in status.txt. "restart" has it put the new version in place once
# this window is closed, then open it.
$script:UpdateState = 'none'; $script:UpdateVersion = ''; $script:UpdateHost = $null; $script:UpdateBar = $null; $script:UpdateLine = $null

function Read-UpdateFile([string]$Name) {
    try { $file = Join-Path $env:NEBULA_UPDATE_DIR $Name; if (Test-Path -LiteralPath $file -PathType Leaf) { return [System.IO.File]::ReadAllText($file).Trim() } } catch { }
    return ''
}

function Show-UpdateBanner {
    if ($null -eq $script:UpdateHost) { return }
    $script:UpdateHost.Children.Clear(); $script:UpdateBar=$null; $script:UpdateLine=$null
    if ($script:UpdateState -in @('none','no')) { return }
    $card=New-Object System.Windows.Controls.Border; $card.CornerRadius=[System.Windows.CornerRadius]::new(16); $card.Padding=[System.Windows.Thickness]::new(22,14,16,14); $card.BorderThickness=[System.Windows.Thickness]::new(1)
    $card.Background=[System.Windows.Media.SolidColorBrush]::new((ThemeColor @(238,24,20,46))); $card.BorderBrush=[System.Windows.Media.SolidColorBrush]::new((ThemeColor @(150,139,108,255)))
    $dock=New-Object System.Windows.Controls.DockPanel
    $words=New-Object System.Windows.Controls.StackPanel; $words.VerticalAlignment='Center'
    if ($script:UpdateState -in @('offer','error')) {
        $row=New-Object System.Windows.Controls.StackPanel; $row.Orientation='Horizontal'; $row.VerticalAlignment='Center'; $row.Margin=[System.Windows.Thickness]::new(18,0,0,0)
        $yes=Button $(if ($script:UpdateState -eq 'error') { 'Réessayer' } else { 'Oui' }) { Start-NebulaUpdate } $true; $yes.Margin=[System.Windows.Thickness]::new(0,0,8,0); $yes.Padding=[System.Windows.Thickness]::new(28,9,28,9)
        $no=Button $(if ($script:UpdateState -eq 'error') { 'Plus tard' } else { 'Non' }) { $script:UpdateState='no'; Show-UpdateBanner }; $no.Margin=[System.Windows.Thickness]::new(0); $no.Padding=[System.Windows.Thickness]::new(24,9,24,9)
        [void]$row.Children.Add($yes); [void]$row.Children.Add($no); [System.Windows.Controls.DockPanel]::SetDock($row,'Right'); [void]$dock.Children.Add($row)
    }
    if ($script:UpdateState -eq 'offer') {
        [void]$words.Children.Add((Txt 'Une nouvelle mise à jour est disponible. Voulez-vous la faire ?' 16 '#FFFFFF' 'SemiBold'))
        $script:UpdateLine=Txt ('Version ' + $script:UpdateVersion + '. Nebula redémarre tout seul, tes réglages et tes sauvegardes ne changent pas.') 13 '#D8E0E9'
    } elseif ($script:UpdateState -eq 'error') {
        [void]$words.Children.Add((Txt 'La mise à jour n''a pas pu être téléchargée.' 16 '#FFFFFF' 'SemiBold'))
        $script:UpdateLine=Txt 'Vérifie ta connexion. Ta version actuelle n''a pas changé.' 13 '#D8E0E9'
    } else {
        [void]$words.Children.Add((Txt ('Mise à jour vers la version ' + $script:UpdateVersion) 16 '#FFFFFF' 'SemiBold'))
        $script:UpdateLine=Txt 'Téléchargement...' 13 '#D8E0E9'
    }
    $script:UpdateLine.TextWrapping='Wrap'; [void]$words.Children.Add($script:UpdateLine)
    if ($script:UpdateState -eq 'loading') {
        $track=New-Object System.Windows.Controls.ProgressBar; $track.Height=6; $track.Maximum=100; $track.BorderThickness=[System.Windows.Thickness]::new(0); $track.Margin=[System.Windows.Thickness]::new(0,10,0,2)
        $track.Background=[System.Windows.Media.SolidColorBrush]::new((ThemeColor @(60,255,255,255))); $track.Foreground=[System.Windows.Media.SolidColorBrush]::new((ThemeColor @(255,139,108,255)))
        $script:UpdateBar=$track; [void]$words.Children.Add($track)
    }
    [void]$dock.Children.Add($words); $card.Child=$dock; [void]$script:UpdateHost.Children.Add($card)
}

function Start-NebulaUpdate {
    if (@(Get-Process -Name 'vodka','game_scarlett_master' -ErrorAction SilentlyContinue).Count -gt 0) {
        if ($null -ne $script:UpdateLine) { $script:UpdateLine.Text='Ferme d''abord le jeu, puis clique encore sur Oui.' }
        return
    }
    try { [System.IO.File]::Delete((Join-Path $env:NEBULA_UPDATE_DIR 'status.txt')) } catch { }
    [System.IO.File]::WriteAllText((Join-Path $env:NEBULA_UPDATE_DIR 'yes'),'yes')
    $script:UpdateState='loading'; Show-UpdateBanner
}

function Update-NebulaBanner {
    if ($script:UpdateState -eq 'none') {
        $found=Read-UpdateFile 'offer.txt'; if (-not $found) { return }
        $script:UpdateVersion=$found; $script:UpdateState='offer'; Show-UpdateBanner; return
    }
    if ($script:UpdateState -ne 'loading') { return }
    $said=Read-UpdateFile 'status.txt'
    if ($said -eq 'error') { $script:UpdateState='error'; Show-UpdateBanner; return }
    if ($said -eq 'ready') {
        $script:UpdateState='restart'; $script:UpdateTimer.Stop()
        [System.IO.File]::WriteAllText((Join-Path $env:NEBULA_UPDATE_DIR 'restart'),'restart')
        $script:Window.Close(); return
    }
    if ($said -match '^\d+$' -and $null -ne $script:UpdateBar) { $script:UpdateBar.Value=[int]$said; $script:UpdateLine.Text='Téléchargement : ' + $said + ' %. Nebula redémarre ensuite tout seul.' }
}

function Start-UpdateWatch {
    if ([string]::IsNullOrWhiteSpace($env:NEBULA_UPDATE_DIR) -or -not (Test-Path -LiteralPath $env:NEBULA_UPDATE_DIR -PathType Container)) { return }
    $script:UpdateTimer=New-Object System.Windows.Threading.DispatcherTimer; $script:UpdateTimer.Interval=[TimeSpan]::FromMilliseconds(500)
    $script:UpdateTimer.Add_Tick({ try { Update-NebulaBanner } catch { Write-NebulaLog ('Mise à jour : ' + $_.Exception.Message) } })
    $script:UpdateTimer.Start()
}

function Page-Home {
    $session = $null; try { $session = Get-LastSessionReport } catch { Write-NebulaLog ('Analyse de session impossible : ' + $_.Exception.Message) }
    $script:HeroHost.Height=$(if ($null -ne $session) { 640 } else { 560 }); $script:HeroHost.ClipToBounds=$true
    [void]$script:HeroHost.Children.Add((New-CinematicBackdrop $session))
    $script:UpdateHost=New-Object System.Windows.Controls.StackPanel; $script:UpdateHost.VerticalAlignment='Top'; $script:UpdateHost.Margin=[System.Windows.Thickness]::new(30,58,30,0); [void]$script:HeroHost.Children.Add($script:UpdateHost); Show-UpdateBanner
    try { Update-CareReview $session } catch { Write-NebulaLog ('Bilan de la partie impossible : ' + $_.Exception.Message) }
    if (-not (Test-EnginePresent)) { [void]$script:Stack.Children.Add((New-EngineMissingCard)) }
    $script:CareHost=New-Object System.Windows.Controls.StackPanel; $script:CareHost.Margin=[System.Windows.Thickness]::new(0,14,0,0); [void]$script:Stack.Children.Add($script:CareHost); Show-CareCard
    $script:HogHost=New-Object System.Windows.Controls.StackPanel; $script:HogHost.Margin=[System.Windows.Thickness]::new(0,14,0,0); [void]$script:Stack.Children.Add($script:HogHost); Show-CpuHogs; Start-CpuHogCheck
    # Simple mode: three plain choices; each opens GRAPHIQUES with the values selected, nothing is written before « Appliquer ».
    $simple=Panel 18; $simple.Background=[System.Windows.Media.Brushes]::Transparent; $simple.BorderThickness=[System.Windows.Thickness]::new(0); $simple.Padding=[System.Windows.Thickness]::new(0,8,0,8); $sv=New-Object System.Windows.Controls.StackPanel
    [void]$sv.Children.Add((Txt-Display 'Comment veux-tu jouer ?' 28))
    [void]$sv.Children.Add((Txt 'Choisis un style : Nebula prépare les réglages adaptés à ta carte. Tu vérifies, puis tu cliques APPLIQUER (tes réglages actuels sont sauvegardés avant).' 11 '#D6C8BE'))
    $hwS=$script:HardwareProfile; $vramS=[int]$hwS.VramGb; $smallS=($vramS -gt 0 -and $vramS -le 8)
    $choices=New-Object System.Windows.Controls.Primitives.UniformGrid; $choices.Columns=3; $choices.Margin=[System.Windows.Thickness]::new(0,14,-14,0)
    $fluidText=$(if ($smallS) { 'Pour les petites configs : le moins de VRAM, RAM et GPU possible, sans freeze en ville.' } else { 'Le plus d''images par seconde, image correcte.' })
    $beauText=$(if ($hwS.IsNvidiaRtx) { 'DLSS 5 visible (modèle 50 %), textures 16×. Demande une RTX; coûte des FPS.' } else { 'Qualité haute, textures filtrées en 16×.' })
    foreach ($c in @(
        @('FLUIDE','E945','#D9D6CF', $fluidText, { Set-Page 'graphics'; if ($script:HardwareProfile.VramGb -gt 0 -and $script:HardwareProfile.VramGb -le 8) { Apply-SmallVramGuard } else { Apply-GraphicsPreset 'Performances' } }),
        @('ÉQUILIBRÉ','E9E9','#A98CFF', 'Bon compromis entre beauté et fluidité pour ta carte.', { Set-Page 'graphics'; Apply-GraphicsPreset 'Équilibré' }),
        @('LE PLUS BEAU','E790','#D9D6CF', $beauText, { Set-Page 'graphics'; if ($script:HardwareProfile.IsNvidiaRtx) { Apply-Dlss5VisibleProfile } else { Apply-GraphicsPreset 'Qualité' } })
    )) {
        $cb=New-Object System.Windows.Controls.Border; $cb.Cursor='Hand'; $cb.Margin=[System.Windows.Thickness]::new(0,0,14,0); $cb.Padding=[System.Windows.Thickness]::new(18,18,18,18)
        $tone=$(if ($script:UiTheme -eq 'ember') { '#F97316' } else { $c[2] })
        $rest=New-CardFill $tone 62 14; $lit=New-CardFill $tone 120 34
        $cb.Background=$rest; $cb.BorderThickness=[System.Windows.Thickness]::new(0); $cb.CornerRadius=[System.Windows.CornerRadius]::new(16)
        $cb.Add_MouseEnter({ param($s,$e) $s.Background=$lit }.GetNewClosure())
        $cb.Add_MouseLeave({ param($s,$e) $s.Background=$rest }.GetNewClosure())
        $cs=New-Object System.Windows.Controls.StackPanel
        $row=New-Object System.Windows.Controls.StackPanel; $row.Orientation='Horizontal'
        $tile=New-IconTile $c[1] $tone 36; $tile.Margin=[System.Windows.Thickness]::new(0,0,11,0); [void]$row.Children.Add($tile)
        $ct=Txt $c[0] 16 '#FFFFFF' 'Bold'; $ct.VerticalAlignment='Center'; [void]$row.Children.Add($ct); [void]$cs.Children.Add($row)
        $d=Txt $c[3] 11 '#D3CCE4'; $d.TextWrapping='Wrap'; $d.Margin=[System.Windows.Thickness]::new(0,9,0,0); [void]$cs.Children.Add($d)
        $cb.Child=$cs; $action=$c[4]; $cb.Add_MouseLeftButtonUp({ try { & $action } catch { Write-NebulaLog ('Choix simple : ' + $_.Exception.Message) } }.GetNewClosure())
        Add-Tilt3D $cb 3
        [void]$choices.Children.Add($cb)
    }
    [void]$sv.Children.Add($choices); $simple.Child=$sv; [void]$script:Stack.Children.Add($simple)
    $upscaler=Get-ComboValue $script:Controls['upscaler']; if([string]::IsNullOrWhiteSpace($upscaler)){$upscaler='Default'}
    $mode=Get-ComboValue $script:Controls['upscaler_mode']; if([string]::IsNullOrWhiteSpace($mode)){$mode='Default'}
    $generator=Get-ComboValue $script:Controls['frame_generator']; if([string]::IsNullOrWhiteSpace($generator)){$generator='Default'}
    $frames=Get-ComboValue $script:Controls['frame_generation']; if([string]::IsNullOrWhiteSpace($frames)){$frames='Off'}
    $data=@(@('IMAGE',($upscaler.ToUpperInvariant() + ' • ' + $mode),'Réglage actuellement sélectionné'),@('MOUVEMENT',($generator.ToUpperInvariant() + ' Frame Gen • ' + $frames),('Cap de base : ' + $($cap=Get-ComboValue $script:Controls['frame_rate']; if([string]::IsNullOrWhiteSpace($cap) -or $cap -eq 'default'){'défaut du jeu'}else{$cap + ' FPS'}))),@('PIPELINES',$script:PipelinePrepStatus,'Cache dédié au GPU et au pilote'))
    $now=New-Object System.Windows.Controls.Primitives.UniformGrid; $now.Columns=3; $now.Margin=[System.Windows.Thickness]::new(4,6,0,24)
    foreach ($x in $data) { $inner=New-Object System.Windows.Controls.StackPanel; $inner.Margin=[System.Windows.Thickness]::new(0,0,24,0); [void]$inner.Children.Add((Txt $x[0] 12 '#A0ADBF')); [void]$inner.Children.Add((Txt $x[1] 15 '#EDF4FA' 'SemiBold')); [void]$inner.Children.Add((Txt $x[2] 12 '#A0ADBF')); [void]$now.Children.Add($inner) }
    [void]$script:Stack.Children.Add($now)
    if ((Get-ShaderHeapState) -eq 'missing') {
        $hp=Panel 18 '#EA7694'; $hv=New-Object System.Windows.Controls.StackPanel
        [void]$hv.Children.Add((Txt 'Un réglage NVIDIA anti-crash a disparu' 15 '#EA7694' 'Bold'))
        $ht=Txt 'Une mise à jour du pilote peut l''effacer. Sans lui, NVIDIA garde peu de mémoire pour les shaders du jeu et la carte peut décrocher en pleine partie. Le bouton le remet pour ce jeu seulement; Windows te demandera l''autorisation.' 13 '#F3F6FA'; $ht.TextWrapping='Wrap'; [void]$hv.Children.Add($ht)
        $hb=Button 'Remettre le réglage' { if (Repair-ShaderHeap) { Set-Page 'home' } } $true; $hb.Margin=[System.Windows.Thickness]::new(0,12,0,0); $hb.HorizontalAlignment='Left'; [void]$hv.Children.Add($hb)
        $hp.Child=$hv; [void]$script:Stack.Children.Add($hp)
    }
    $dispHome = Get-DisplayCheck
    if ($dispHome.Wrong) {
        $dp=Panel 18 '#EA7694'; $dv=New-Object System.Windows.Controls.StackPanel
        [void]$dv.Children.Add((Txt 'TON ÉCRAN N''EST PAS À SA RÉSOLUTION' 13 '#EA7694' 'Bold'))
        [void]$dv.Children.Add((Txt ('Windows l''affiche en {0}×{1} alors qu''il est fait pour {2}×{3}. Le jeu sort alors à cette taille et l''écran l''étire : image floue et déformée. Remets {2}×{3} (recommandé) dans les paramètres d''affichage.' -f $dispHome.CurrentW,$dispHome.CurrentH,$dispHome.NativeW,$dispHome.NativeH) 11 '#F3F6FA'))
        $db=Button 'OUVRIR LES PARAMÈTRES D''AFFICHAGE' { Start-Process 'ms-settings:display' } $true; $db.Margin=[System.Windows.Thickness]::new(0,10,0,0); $db.HorizontalAlignment='Left'; [void]$dv.Children.Add($db)
        $dp.Child=$dv; [void]$script:Stack.Children.Add($dp)
    }
    if ($script:HardwareProfile.IsNvidiaRtx) {
        $g5=Panel 18 '#62D8C8'; $g=New-Object System.Windows.Controls.StackPanel
        $nrOn = ([string]$script:Ini['neural_rendering'] -eq 'on')
        [void]$g.Children.Add((Txt $(if ($nrOn) { 'GRAPHISMES DLSS 5 ACTIFS' } else { 'GRAPHISMES DLSS 5 + FPS EN UN CLIC' }) 14 '#78E0D3' 'Bold'))
        [void]$g.Children.Add((Txt $(if ($nrOn) { 'DLSS 5 Neural Rendering est activé dans tes réglages (intensité ' + $(if ($script:Ini['neural_rendering_scale']) { $script:Ini['neural_rendering_scale'] } else { '100%' }) + ').' } else { 'Nebula installe DLSS 5 Neural Rendering tout seul s''il manque, puis règle tout pour une image plus belle et des FPS : rien à faire à la main. Expérimental, à essayer en jeu.' }) 11 '#C0CAD7'))
        $gb=New-Object System.Windows.Controls.WrapPanel; $gb.Margin=[System.Windows.Thickness]::new(0,10,0,0)
        if (-not $nrOn) { [void]$gb.Children.Add((Button 'GRAPHISMES DLSS 5 + FPS' { Start-Dlss5Graphics } $true)) }
        if (Get-LastDlss5Backup) { [void]$gb.Children.Add((Button 'REVENIR À MES RÉGLAGES D''AVANT' { Restore-BeforeDlss5 })) }
        [void]$g.Children.Add($gb); $g5.Child=$g; [void]$script:Stack.Children.Add($g5)
    }

    try {
        $missingRt = @(Get-RuntimeOverview | Where-Object { $_.Official -and $_.Wanted -and $_.State -eq 'absent' })
        if ($missingRt.Count -gt 0) {
            $rp=Panel 18 '#FFD18D'; $rv=New-Object System.Windows.Controls.StackPanel
            [void]$rv.Children.Add((Txt 'RUNTIMES MANQUANTS POUR TA CARTE' 13 '#FFD18D' 'Bold'))
            [void]$rv.Children.Add((Txt (($missingRt | ForEach-Object { $_.Label + ' : ' + $_.Use }) -join [Environment]::NewLine) 11 '#F3F6FA'))
            $rb=Button 'INSTALLER CE QUI MANQUE' { Install-MissingRuntimes } $true; $rb.Margin=[System.Windows.Thickness]::new(0,10,0,0); $rb.HorizontalAlignment='Left'; [void]$rv.Children.Add($rb)
            $rp.Child=$rv; [void]$script:Stack.Children.Add($rp)
        }
    } catch { Write-NebulaLog ('Bilan des runtimes impossible : ' + $_.Exception.Message) }
    if ($null -ne $session) {
        $sp=Panel 18 '#62D8C8'; $sv=New-Object System.Windows.Controls.StackPanel
        [void]$sv.Children.Add((Txt ('ANALYSE DE TA DERNIÈRE SESSION  •  ' + $session.When.ToString('dd/MM HH:mm')) 13 '#62D8C8' 'Bold'))
        $memory = if ($session.BudgetMb -gt 0) { ' • VRAM max ' + $session.CardMb + ' / ' + $session.BudgetMb + ' Mo' } else { '' }
        [void]$sv.Children.Add((Txt ('Images calculées par le jeu (avant Frame Generation) : ' + $session.AvgFps + ' FPS en moyenne, ' + $session.LowFps + ' au plus bas' + $memory + ' • saccades : ' + $session.Hitches) 12 '#F3F6FA' 'SemiBold'))
        [void]$sv.Children.Add((Txt ('Session ' + $session.Verdict + ' (préparation CPU ≈ ' + $session.PrepMs + ' ms par image, attente GPU dans les saccades ≈ ' + $session.GpuWaitMs + ' ms). Lu dans le journal de Nebula Engine, qui ne fait pas ce bilan lui-même.') 11 '#B2BECE'))
        if ($session.Tips.Count -gt 0) { [void]$sv.Children.Add((Txt ('• ' + ($session.Tips -join ([Environment]::NewLine + '• '))) 11 '#E9D8B8')) }
        if ([string]$script:Config.launch.rt -eq 'off') {
            [void]$sv.Children.Add((Button 'REMETTRE LE RAY TRACING (MATÉRIEL)' { Restore-RayTracing } $true))
        }
        $crash = $null; try { $crash = Get-CrashSummary } catch { }
        if ($null -ne $crash -and $crash.Week -gt 0) {
            [void]$sv.Children.Add((Txt ('CRASHS (7 DERNIERS JOURS) : ' + $crash.Week + ' • dernier le ' + $crash.Last.ToString('dd/MM à HH:mm') + ', ' + $crash.Where + '.') 11 '#F87171' 'Bold'))
            [void]$sv.Children.Add((Txt ('• ' + $crash.Tip) 11 '#A89F96'))
        }
        if (@($session.HitchCauses).Count -gt 0) {
            $parts = @($session.HitchCauses | ForEach-Object { $script:HitchCauseText[$_.Key][0] + ' ' + $_.Count + ' (≈ ' + $_.AvgMs + ' ms)' })
            [void]$sv.Children.Add((Txt ('SACCADES PAR CAUSE : ' + ($parts -join '   •   ')) 11 '#F5F2EE' 'Bold'))
            foreach ($c in @($session.HitchCauses | Where-Object { $_.Key -ne 'other' } | Select-Object -First 2)) {
                $info = $script:HitchCauseText[$c.Key]
                [void]$sv.Children.Add((Txt ('• ' + $info[0] + ' : ' + $info[1] + '. ' + $info[2]) 11 '#A89F96'))
            }
        }
        $sp.Child=$sv; [void]$script:Stack.Children.Add($sp)
    }
    $preflight = Get-LaunchPreflight $script:Ini
    if ($preflight.Count -gt 0) {
        $pf=Panel 18 '#EDB7CA'; $p=New-Object System.Windows.Controls.StackPanel
        [void]$p.Children.Add((Txt 'VÉRIFICATION AVANT LANCEMENT' 13 '#EDB7CA' 'Bold'))
        [void]$p.Children.Add((Txt ('Nebula a relu tes réglages comme Nebula Engine le fera. Nebula Engine ne le signale que dans son journal, une fois le jeu lancé :' + [Environment]::NewLine + '• ' + ($preflight -join ([Environment]::NewLine + '• '))) 11 '#F3F6FA'))
        $pf.Child=$p; [void]$script:Stack.Children.Add($pf)
    }
    $shaderHealth = Get-ShaderReplaceHealth
    if ($shaderHealth.Missing.Count -gt 0) {
        $sh=Panel 18 '#FF9D8F'; $s=New-Object System.Windows.Controls.StackPanel
        [void]$s.Children.Add((Txt 'SHADERS OPTIMISÉS DE Nebula Engine INCOMPLETS' 13 '#FF9D8F' 'Bold'))
        [void]$s.Children.Add((Txt ($shaderHealth.Missing.Count.ToString() + ' fichier(s) de liaison manquent dans shader-replace (mise à jour faite depuis l''updater 0.7.1). Nebula Engine utilise alors des shaders traduits à la place de ses 4 shaders optimisés : moins de FPS (Nebula Engine annonce +8 à +15 % avec eux). Nebula ajoute seulement les fichiers manquants, depuis la publication officielle vérifiée par SHA-256.') 11 '#F3F6FA'))
        $fix=Button 'RÉPARER LES SHADERS Nebula Engine' { Repair-ShaderReplace } $true; $fix.Margin=[System.Windows.Thickness]::new(0,10,0,0); $fix.HorizontalAlignment='Left'; [void]$s.Children.Add($fix)
        $sh.Child=$s; [void]$script:Stack.Children.Add($sh)
    }
    $legacyPlan = Get-LegacyConversion $script:Ini
    $homeInvalid = Get-InvalidVodkaSettings
    if ($homeInvalid.Count -gt 0 -or $script:DataDirDiverges -or $legacyPlan.Needed) {
        $warn=Panel 18; $w=New-Object System.Windows.Controls.StackPanel
        [void]$w.Children.Add((Txt 'NEBULA CONVERTIT CE QUE Nebula Engine IGNORERAIT' 13 '#FFD18D' 'Bold'))
        if ($legacyPlan.Notes.Count -gt 0) {
            [void]$w.Children.Add((Txt ('Ton settings.ini contient des valeurs d''une ancienne couche que ' + $script:EngineName + ' ' + $script:VodkaVersion + ' ne lit pas. Au lancement, Nebula leur applique déjà l''équivalent qui marche (sans modifier le fichier). « Convertir » les écrit pour de bon, avec une copie de sécurité :') 11 '#E9D8B8'))
            [void]$w.Children.Add((Txt ('• ' + ($legacyPlan.Notes -join ([Environment]::NewLine + '• '))) 11 '#F3F6FA'))
            $convert=Button 'CONVERTIR DANS LE FICHIER' { Convert-LegacyVodkaSettings } $true; $convert.Margin=[System.Windows.Thickness]::new(0,10,0,0); $convert.HorizontalAlignment='Left'; [void]$w.Children.Add($convert)
        } elseif ($homeInvalid.Count -gt 0) { [void]$w.Children.Add((Txt ('Valeurs refusées par Nebula Engine : ' + (($homeInvalid | Select-Object -First 4) -join ' • ') + '. Ouvre Réglages graphiques puis Appliquer pour les remplacer.') 11 '#E9D8B8')) }
        if ($script:DataDirDiverges) { [void]$w.Children.Add((Txt 'Nebula et le launcher Nebula Engine officiel utilisent deux dossiers de données différents (réglages et sauvegardes séparés). Voir Outils > Dossier de données.' 11 '#E9D8B8')) }
        $warn.Child=$w; [void]$script:Stack.Children.Add($warn)
    }
}

function Section([string]$Title,[string]$Subtitle) {
    if ($script:UiTheme -eq 'ember') { return (Section-Ember $Title $Subtitle) }
    $s=New-Object System.Windows.Controls.StackPanel; $s.Margin=[System.Windows.Thickness]::new(0,4,0,6)
    [void]$s.Children.Add((Txt $Title 18 '#F0F5F9' 'SemiBold'))
    if ($Subtitle) { $sub = Txt $Subtitle 11 '#8C9BB0'; $sub.Margin=[System.Windows.Thickness]::new(0,2,0,4); [void]$s.Children.Add($sub) }
    return $s
}

# ---------------------------------------------------------------------------------------------------------
# Nebula 1.17.2 interface: chips, icon tiles, Ember headers and sections, preset cards, MFG-Unlocker panel,
# DLSS 5 panel and the compatibility card. Everything below reads the real controls and files; nothing here
# writes a setting by itself (the existing « Appliquer » still does, after its backup).
# ---------------------------------------------------------------------------------------------------------
function Get-UiColor([string]$Hex) { return [System.Windows.Media.Color]([System.Windows.Media.ColorConverter]::ConvertFromString($Hex)) }
function Get-UiTint([string]$Hex,[int]$Alpha) { $c = Get-UiColor $Hex; return [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb($Alpha,$c.R,$c.G,$c.B)) }

function Set-Chip($Chip,[string]$Text,[string]$Color) {
    if ($null -eq $Chip) { return }
    $Chip.Background = Get-UiTint $Color 40; $Chip.BorderBrush = Get-UiTint $Color 0
    $Chip.Child.Text = (ConvertTo-UiCase $Text); $Chip.Child.Foreground = [System.Windows.Media.SolidColorBrush]::new((Get-UiColor $Color))
}
function New-Chip([string]$Text,[string]$Color='#FDBA74',[double]$Size=9.5) {
    $Size = [Math]::Max(11.0,$Size)
    $b = New-Object System.Windows.Controls.Border
    $b.BorderThickness = [System.Windows.Thickness]::new(1); $b.CornerRadius = [System.Windows.CornerRadius]::new(10)
    $b.Padding = [System.Windows.Thickness]::new(9,3,9,3); $b.HorizontalAlignment = 'Left'; $b.VerticalAlignment = 'Center'
    $t = New-Object System.Windows.Controls.TextBlock; $t.FontSize = $Size; $t.FontWeight = [System.Windows.FontWeights]::Bold
    $t.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI Variable Display, Segoe UI'); $t.TextTrimming = 'CharacterEllipsis'
    $b.Child = $t; Set-Chip $b $Text $Color
    return $b
}
function Get-UiAccent { if ($script:UiTheme -eq 'ember') { return '#FB923C' } return '#A879FF' }
# A raised card: lit from above, darker underneath, with a thicker lower edge.
function New-CardFill([string]$Color,[int]$Top=58,[int]$Bottom=16) {
    $c = Get-UiColor $Color
    $mix = { param($k,$base) [byte][Math]::Min(255,$base + $k) }
    $b = New-Object System.Windows.Media.LinearGradientBrush; $b.StartPoint = [System.Windows.Point]::new(0.3,0); $b.EndPoint = [System.Windows.Point]::new(0.7,1)
    [void]$b.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(226,(& $mix ($c.R*$Top/255*0.62) 24),(& $mix ($c.G*$Top/255*0.62) 23),(& $mix ($c.B*$Top/255*0.62) 38)),0))
    [void]$b.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(230,(& $mix ($c.R*$Bottom/255*0.3) 14),(& $mix ($c.G*$Bottom/255*0.3) 14),(& $mix ($c.B*$Bottom/255*0.3) 25)),1))
    $b.Freeze(); return $b
}
function New-CardEdge([string]$Color,[int]$Strength=200) {
    $c = Get-UiColor $Color
    $b = New-Object System.Windows.Media.LinearGradientBrush; $b.StartPoint = [System.Windows.Point]::new(0,0); $b.EndPoint = [System.Windows.Point]::new(0,1)
    [void]$b.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb($Strength,$c.R,$c.G,$c.B),0))
    [void]$b.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb([int]($Strength/4),$c.R,$c.G,$c.B),0.6))
    [void]$b.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb($Strength,[byte]($c.R*.55),[byte]($c.G*.55),[byte]($c.B*.55)),1))
    $b.Freeze(); return $b
}
function New-IconTile([string]$Code,[string]$Color='#FB923C',[double]$Box=34) {
    $b = New-Object System.Windows.Controls.Border; $b.Width = $Box; $b.Height = $Box
    $b.CornerRadius = [System.Windows.CornerRadius]::new(10); $b.BorderThickness = [System.Windows.Thickness]::new(0)
    $tc = Get-UiColor $Color; $fill = [System.Windows.Media.LinearGradientBrush]::new([System.Windows.Media.Color]::FromArgb(90,$tc.R,$tc.G,$tc.B),[System.Windows.Media.Color]::FromArgb(18,$tc.R,$tc.G,$tc.B),[System.Windows.Point]::new(0,0),[System.Windows.Point]::new(1,1))
    $fill.Freeze(); $b.Background = $fill; $b.BorderBrush = Get-UiTint $Color 110
    $t = New-Object System.Windows.Controls.TextBlock; $t.Text = [string][char][Convert]::ToInt32($Code,16)
    $t.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe Fluent Icons, Segoe MDL2 Assets'); $t.FontSize = [Math]::Round($Box * 0.46)
    $t.Foreground = [System.Windows.Media.SolidColorBrush]::new((Get-UiColor $Color)); $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'
    $b.Child = $t
    return $b
}

# Section titles get an icon by their first word(s); unknown titles keep a neutral layers icon.
$script:SectionIcons = [ordered]@{
    'RENDU'='E7F4'; 'FLUIDITÉ'='E945'; 'FLOUS'='E890'; 'RÉGLAGES INTERNES'='E9D9'; 'MOTEUR'='E713'; 'MFG'='E945'; 'DLSS 5'='E8B9'
    'COMPATIBILITÉ'='E9D9'; 'PROFILS'='E790'; 'SAUVEGARDE'='E74E'; 'POINTS'='E74E'; 'MODS'='EA86'; 'FICHIERS'='E8B7'; 'MONITEUR'='E9D9'
}
function Section-Ember([string]$Title,[string]$Subtitle) {
    $g = New-Object System.Windows.Controls.Grid; $g.Margin = [System.Windows.Thickness]::new(0,2,0,10)
    $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = [System.Windows.GridLength]::Auto
    $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
    [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)
    $code = 'E81E'; foreach ($k in $script:SectionIcons.Keys) { if ($Title.ToUpperInvariant().StartsWith($k)) { $code = $script:SectionIcons[$k]; break } }
    $tile = New-IconTile $code; $tile.Margin = [System.Windows.Thickness]::new(0,1,12,0); $tile.VerticalAlignment = 'Top'
    [void]$g.Children.Add($tile)
    $s = New-Object System.Windows.Controls.StackPanel
    [void]$s.Children.Add((Txt $Title 15.5 '#FFF4E8' 'SemiBold'))
    if ($Subtitle) { $sub = Txt $Subtitle 10.5 '#A8968A'; $sub.Margin = [System.Windows.Thickness]::new(0,2,0,0); [void]$s.Children.Add($sub) }
    [System.Windows.Controls.Grid]::SetColumn($s,1); [void]$g.Children.Add($s)
    return $g
}

function Header-Ember([string]$Tag,[string]$Title,[string]$Description) {
    $s = New-Object System.Windows.Controls.StackPanel; $s.Margin = [System.Windows.Thickness]::new(0,2,0,18)
    $chip = New-Chip $Tag '#FDBA74' 9.5; [void]$s.Children.Add($chip)
    $titleText = Txt $Title 34 '#FFF7ED' 'SemiBold'; $titleText.Margin = [System.Windows.Thickness]::new(0,8,0,2)
    $warm = New-Object System.Windows.Media.LinearGradientBrush; $warm.StartPoint = [System.Windows.Point]::new(0,0); $warm.EndPoint = [System.Windows.Point]::new(1,0)
    [void]$warm.GradientStops.Add([System.Windows.Media.GradientStop]::new((Get-UiColor '#FFF7ED'),0))
    [void]$warm.GradientStops.Add([System.Windows.Media.GradientStop]::new((Get-UiColor '#FDBA74'),0.55))
    [void]$warm.GradientStops.Add([System.Windows.Media.GradientStop]::new((Get-UiColor '#F97316'),1))
    $warm.Freeze(); $titleText.Foreground = $warm
    [void]$s.Children.Add($titleText)
    $d = Txt $Description 12.5 '#BCA99A'; $d.MaxWidth = 980; $d.HorizontalAlignment = 'Left'; [void]$s.Children.Add($d)
    $line = New-Object System.Windows.Controls.Border; $line.Height = 2; $line.CornerRadius = [System.Windows.CornerRadius]::new(1); $line.Margin = [System.Windows.Thickness]::new(0,12,0,0)
    $lineBrush = New-Object System.Windows.Media.LinearGradientBrush; $lineBrush.StartPoint = [System.Windows.Point]::new(0,0); $lineBrush.EndPoint = [System.Windows.Point]::new(1,0)
    [void]$lineBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(255,249,115,22),0))
    [void]$lineBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(150,245,158,11),0.35))
    [void]$lineBrush.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(0,245,158,11),1))
    $lineBrush.Freeze(); $line.Background = $lineBrush
    # The accent line draws itself in once per page (one short animation, no timer).
    $grow = New-Object System.Windows.Media.ScaleTransform 0.0,1.0; $line.RenderTransformOrigin = [System.Windows.Point]::new(0,0.5); $line.RenderTransform = $grow
    $anim = New-Object System.Windows.Media.Animation.DoubleAnimation 0.0,1.0,([System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(650)))
    $ease = New-Object System.Windows.Media.Animation.CubicEase; $ease.EasingMode = 'EaseOut'; $anim.EasingFunction = $ease
    $grow.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty,$anim)
    [void]$s.Children.Add($line)
    return $s
}

# A small tile: caption over a chip, used by the MFG, DLSS 5 and compatibility panels.
function New-StateTile([string]$Caption,[string]$Text,[string]$Color) {
    $b = New-Object System.Windows.Controls.Border; $b.CornerRadius = [System.Windows.CornerRadius]::new(10)
    $b.Background = [System.Windows.Media.SolidColorBrush]::new($(if ($script:UiTheme -eq 'ember') { [System.Windows.Media.Color]::FromArgb(210,24,18,14) } else { [System.Windows.Media.Color]::FromRgb(26,26,31) })); $b.BorderBrush = Get-UiTint (Get-UiAccent) $(if ($script:UiTheme -eq 'ember') { 60 } else { 0 })
    $b.BorderThickness = [System.Windows.Thickness]::new(1); $b.Padding = [System.Windows.Thickness]::new(11,9,11,10); $b.Margin = [System.Windows.Thickness]::new(0,0,8,8)
    $s = New-Object System.Windows.Controls.StackPanel
    $cap = Txt $Caption 9 '#A8968A' 'Bold'; $cap.Margin = [System.Windows.Thickness]::new(0,0,0,5); [void]$s.Children.Add($cap)
    $chip = New-Chip $Text $Color 10; [void]$s.Children.Add($chip)
    $b.Child = $s; $b.Tag = $chip
    return $b
}

function New-PresetCard([string]$Title,[string]$Desc,[string]$Meter,[scriptblock]$Click,[string]$Badge='',[string]$BadgeColor='#4ADE80') {
    $s = New-Object System.Windows.Controls.StackPanel
    if ($Badge) { $chip = New-Chip $Badge $BadgeColor 9; $chip.Margin = [System.Windows.Thickness]::new(0,0,0,7); [void]$s.Children.Add($chip) }
    [void]$s.Children.Add((Txt $Title 13.5 '#FFF4E8' 'SemiBold'))
    $d = Txt $Desc 10.5 '#BCA99A'; $d.Margin = [System.Windows.Thickness]::new(0,4,0,0); [void]$s.Children.Add($d)
    if ($Meter) { $m = Txt $Meter 9.5 (Get-UiAccent) 'Bold'; $m.Margin = [System.Windows.Thickness]::new(0,8,0,0); [void]$s.Children.Add($m) }
    $b = Button '' $Click
    $b.Content = $s; $b.Width = 229; $b.MinHeight = 118; $b.Padding = [System.Windows.Thickness]::new(14,12,14,12)
    $b.HorizontalContentAlignment = 'Stretch'; $b.VerticalContentAlignment = 'Top'; $b.Margin = [System.Windows.Thickness]::new(0,0,9,9)
    $edgeColor = $(if ($Badge) { $BadgeColor } else { Get-UiAccent })
    $b.Background = New-CardFill $edgeColor 44 10; $b.BorderBrush = New-CardEdge $edgeColor 90; $b.BorderThickness = [System.Windows.Thickness]::new(1)
    Add-Tilt3D $b 2.5
    return $b
}

# Short visual confirmation that a click changed something: the target fades in from half opacity.
function Show-Pulse($Element) {
    if ($null -eq $Element) { return }
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation 0.35,1.0,([System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(380)))
    $Element.BeginAnimation([System.Windows.UIElement]::OpacityProperty,$a)
}

# ---------------------------------------------------------------- MFG-Unlocker -----------------------------
function Get-UiValue([string]$Key,[string]$Fallback) {
    if ($script:Controls.ContainsKey($Key) -and $script:Controls[$Key] -is [System.Windows.Controls.ComboBox]) { $v = [string](Get-ComboValue $script:Controls[$Key]); if ($v) { return $v } }
    return $Fallback
}
function Get-MfgUnlockerState {
    $hw = $script:HardwareProfile
    $comp = $script:VodkaComponents | Where-Object { $_.Id -eq 'MFG' } | Select-Object -First 1
    $file = 'absent'; try { $file = Get-RuntimeFileState (Join-Path $script:CoreRoot $comp.Path) $comp.Sha } catch { }
    $gen = Get-UiValue 'frame_generator' ([string]$script:Ini['frame_generator'])
    $fg = Get-UiValue 'frame_generation' ([string]$script:Ini['frame_generation'])
    $mult = Get-UiValue 'mfgMultiplier' ([string]$script:Config.launch.mfgMultiplier)
    $nr = Get-UiValue 'neural_rendering' ([string]$script:Ini['neural_rendering'])
    $on = if ($script:Controls.ContainsKey('useMfgUnlocker')) { [bool]$script:Controls.useMfgUnlocker.IsChecked } else { [bool]$script:Config.launch.useMfgUnlocker }
    if (-not $on) { $on = Test-MfgAuto; $mult = 'auto' }
    $genOk = $gen -eq 'dlss'; $fgOk = $fg -match '^[2-4]x$'
    $active = [bool]($on -and $hw.MfgUnlockerAvailable -and -not $hw.NativeMfg -and $genOk -and $fgOk -and $file -ne 'absent')
    $factor = if ($fgOk) { [int]$fg.Substring(0,1) } else { 1 }
    if ($active -and $mult -in @('5','6')) { $factor = [int]$mult }
    # Without the Unlocker, an RTX 40 stays at DLSS 2× (the launch check limits it) and an RTX 20/30 has no DLSS FG.
    if ($genOk -and -not $active -and -not $hw.NativeMfg) { if ($hw.IsRtx40) { $factor = [Math]::Min($factor,2) } else { $factor = 1 } }
    $conflict = [bool]($nr -eq 'on' -and -not $hw.IsRtx50 -and ($fgOk -or $active) -and -not ($genOk -and $factor -le 2 -and (Test-Dlss5WithFrameGen $fg $active)))
    return [pscustomobject]@{ File=$file; Gen=$gen; Fg=$fg; Mult=$mult; On=$on; GenOk=$genOk; FgOk=$fgOk; Active=$active; Factor=$factor; Conflict=$conflict }
}

function Set-MfgMode([int]$Factor) {
    $hw = $script:HardwareProfile
    if ($Factor -le 1) {
        if ($script:Controls.ContainsKey('frame_generation')) { Select-Combo $script:Controls.frame_generation 'off' }
        if ($script:Controls.ContainsKey('mfgMultiplier')) { Select-Combo $script:Controls.mfgMultiplier 'auto' }
    } else {
        $needsUnlocker = (-not $hw.NativeMfg) -and ($Factor -gt 2 -or -not ($hw.IsRtx40 -or $hw.IsRtx50))
        if ($needsUnlocker -and -not $hw.MfgUnlockerAvailable) { Message ('Frame Generation ' + $Factor + '× : il faut MFG-Unlocker (RTX 20/30/40 avec le fichier mfg\MFGUnlocker.dll de Nebula Engine) ou une RTX 50. Ce PC ne l''a pas.') 'MFG-Unlocker' 'Information'; return }
        if ($script:Controls.ContainsKey('frame_generator')) { Select-Combo $script:Controls.frame_generator 'dlss' }
        if ($Factor -le 4) {
            if ($script:Controls.ContainsKey('frame_generation')) { Select-Combo $script:Controls.frame_generation ($Factor.ToString() + 'x') }
            if ($script:Controls.ContainsKey('mfgMultiplier')) { Select-Combo $script:Controls.mfgMultiplier 'auto' }
        } else {
            # 5× / 6× exist only in MFG-Unlocker: the engine gets 2× and the Unlocker raises it (its JSON is written at « Appliquer »).
            if ($script:Controls.ContainsKey('frame_generation')) { Select-Combo $script:Controls.frame_generation '2x' }
            if ($script:Controls.ContainsKey('mfgMultiplier')) { Select-Combo $script:Controls.mfgMultiplier ([string]$Factor) }
        }
        if ($needsUnlocker -and $script:Controls.ContainsKey('useMfgUnlocker')) { $script:Controls.useMfgUnlocker.IsChecked = $true }
    }
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = $(if ($Factor -le 1) { 'Frame Generation coupée dans Nebula. Rien n''est écrit avant « Appliquer ».' } else { 'Frame Generation ' + $Factor + '× sélectionnée' + $(if ($Factor -gt 2 -and -not $hw.NativeMfg) { ' via MFG-Unlocker' } else { '' }) + '. Rien n''est écrit avant « Appliquer ».' }) }
    if ($null -ne $script:MfgUi) { Show-Pulse $script:MfgUi.Big }
}

function Update-MfgPanel {
    if ($null -eq $script:MfgUi -or $script:CurrentPage -ne 'graphics') { return }
    $hw = $script:HardwareProfile; $s = Get-MfgUnlockerState; $ui = $script:MfgUi
    switch ($s.File) { 'vérifié' { Set-Chip $ui.File.Tag 'VÉRIFIÉ SHA-256' '#4ADE80' } 'autre version' { Set-Chip $ui.File.Tag 'AUTRE VERSION' '#FBBF24' } default { Set-Chip $ui.File.Tag 'ABSENT' '#F87171' } }
    if ($hw.NativeMfg) { Set-Chip $ui.Card.Tag 'RTX 50 : 3×/4× NATIFS' '#4ADE80' }
    elseif ($hw.MfgUnlockerAvailable) { Set-Chip $ui.Card.Tag $(if ($hw.IsRtx40) { 'RTX 40 COMPATIBLE' } elseif ($hw.IsRtx30) { 'RTX 30 COMPATIBLE' } else { 'RTX 20 COMPATIBLE' }) '#4ADE80' }
    else { Set-Chip $ui.Card.Tag 'NON COMPATIBLE' '#F87171' }
    if ($s.GenOk) { Set-Chip $ui.Gen.Tag 'DLSS' '#4ADE80' } else { Set-Chip $ui.Gen.Tag (([string]$s.Gen).ToUpperInvariant() + ' : PAS DE MFG') '#FBBF24' }
    if ($s.FgOk) { Set-Chip $ui.Fg.Tag ($s.Fg.Replace('x','×')) '#4ADE80' } else { Set-Chip $ui.Fg.Tag 'DÉSACTIVÉE' '#FBBF24' }
    if ($s.On) { Set-Chip $ui.Switch.Tag 'ACTIVÉ' '#4ADE80' } else { Set-Chip $ui.Switch.Tag 'DÉSACTIVÉ' '#FBBF24' }
    if ($s.Active) { Set-Chip $ui.Pill ('ACTIF AU PROCHAIN LANCEMENT  •  ' + $s.Factor + '×') '#4ADE80' }
    elseif ($hw.NativeMfg) { Set-Chip $ui.Pill 'PAS NÉCESSAIRE SUR RTX 50' '#FDBA74' }
    elseif ($hw.MfgUnlockerAvailable -and $s.File -ne 'absent') { Set-Chip $ui.Pill 'PRÊT  •  PAS UTILISÉ AVEC CES RÉGLAGES' '#FBBF24' }
    else { Set-Chip $ui.Pill 'INDISPONIBLE SUR CE PC' '#F87171' }
    $ui.Big.Text = $s.Factor.ToString() + '×'
    $ui.Explain.Text = $(if ($s.Factor -gt 1) { '1 vraie image + ' + ($s.Factor - 1) + ' générée' + $(if ($s.Factor -gt 2) { 's' } else { '' }) + ' : jusqu''à ' + $s.Factor + ' fois plus d''images affichées. La réactivité suit les vraies images : garde au moins 30 vraies images par seconde, sinon le mouvement se dégrade.' } else { 'Pas de Frame Generation : chaque image affichée est une vraie image (latence la plus basse).' })
    $ui.Warn.Text = $(if ($s.Conflict) { 'DLSS 5 est activé avec la Frame Generation : sur RTX 20/30/40, Nebula Engine met DLSS 5 en pause au-dessus de 2× (sur RTX 40), car la carte peut planter. Mets 2× pour voir DLSS 5.' } else { '' })
    $ui.Warn.Visibility = $(if ($s.Conflict) { 'Visible' } else { 'Collapsed' })
    foreach ($n in @($ui.Seg.Keys)) {
        $sel = ([int]$n -eq $s.Factor) -or ([int]$n -eq 1 -and $s.Factor -le 1)
        $ui.Seg[$n].BorderBrush = $(if ($sel) { Get-UiTint '#FB923C' 255 } else { Get-UiTint '#FB923C' 50 })
        $ui.Seg[$n].Background = $(if ($sel) { Get-UiTint '#F97316' 70 } else { [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(200,28,20,15)) })
    }
}

function New-MfgPanel {
    $hw = $script:HardwareProfile
    $p = Panel 20; $body = New-Object System.Windows.Controls.StackPanel
    $head = New-Object System.Windows.Controls.Grid
    $hc0 = New-Object System.Windows.Controls.ColumnDefinition; $hc0.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
    $hc1 = New-Object System.Windows.Controls.ColumnDefinition; $hc1.Width = [System.Windows.GridLength]::Auto
    [void]$head.ColumnDefinitions.Add($hc0); [void]$head.ColumnDefinitions.Add($hc1)
    [void]$head.Children.Add((Section 'MFG-UNLOCKER  •  MULTI FRAME GENERATION' 'Module tiers (dashdogy/MFG-Unlocker) livré avec Nebula Engine : DLSS Frame Generation 3× à 6× sur RTX 20/30/40. Non officiel NVIDIA : plus d''images affichées, parfois plus d''artefacts.'))
    $pill = New-Chip '…' '#FBBF24' 11; $pill.Padding = [System.Windows.Thickness]::new(12,5,12,5); $pill.VerticalAlignment = 'Top'
    [System.Windows.Controls.Grid]::SetColumn($pill,1); [void]$head.Children.Add($pill)
    [void]$body.Children.Add($head)

    $tiles = New-Object System.Windows.Controls.Primitives.UniformGrid; $tiles.Columns = 5; $tiles.Margin = [System.Windows.Thickness]::new(0,4,0,6)
    $tFile = New-StateTile 'FICHIER MFGUNLOCKER.DLL' '…' '#FBBF24'; $tCard = New-StateTile 'CARTE GRAPHIQUE' '…' '#FBBF24'
    $tGen = New-StateTile 'GÉNÉRATEUR D''IMAGES' '…' '#FBBF24'; $tFg = New-StateTile 'FRAME GENERATION Nebula Engine' '…' '#FBBF24'; $tSw = New-StateTile 'MFG-UNLOCKER' '…' '#FBBF24'
    foreach ($t in @($tFile,$tCard,$tGen,$tFg,$tSw)) { [void]$tiles.Children.Add($t) }
    [void]$body.Children.Add($tiles)

    $mid = New-Object System.Windows.Controls.Grid; $mid.Margin = [System.Windows.Thickness]::new(0,2,0,8)
    $m0 = New-Object System.Windows.Controls.ColumnDefinition; $m0.Width = [System.Windows.GridLength]::new(120)
    $m1 = New-Object System.Windows.Controls.ColumnDefinition; $m1.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
    [void]$mid.ColumnDefinitions.Add($m0); [void]$mid.ColumnDefinitions.Add($m1)
    $big = Txt '1×' 44 '#FB923C' 'Bold'; $big.VerticalAlignment = 'Center'
    $bigGlow = New-Object System.Windows.Media.Effects.DropShadowEffect; $bigGlow.Color = (Get-UiColor '#F97316'); $bigGlow.BlurRadius = 18; $bigGlow.ShadowDepth = 0; $bigGlow.Opacity = 0.45; $big.Effect = $bigGlow
    [void]$mid.Children.Add($big)
    $right = New-Object System.Windows.Controls.StackPanel; $right.VerticalAlignment = 'Center'
    $explain = Txt '' 11.5 '#E9DCCF'; [void]$right.Children.Add($explain)
    $warn = Txt '' 11 '#F87171' 'SemiBold'; $warn.Margin = [System.Windows.Thickness]::new(0,6,0,0); [void]$right.Children.Add($warn)
    [System.Windows.Controls.Grid]::SetColumn($right,1); [void]$mid.Children.Add($right)
    [void]$body.Children.Add($mid)

    $segCap = Txt 'CHOISIR EN UN CLIC (règle générateur, Frame Generation et MFG-Unlocker ensemble)' 9.5 '#A8968A' 'Bold'; $segCap.Margin = [System.Windows.Thickness]::new(0,4,0,6); [void]$body.Children.Add($segCap)
    $seg = New-Object System.Windows.Controls.WrapPanel; $segButtons = [ordered]@{}
    foreach ($n in @(1,2,3,4,5,6)) {
        $label = if ($n -eq 1) { 'SANS FG' } else { [string]$n + '×' }
        $btn = Button $label ([scriptblock]::Create("Set-MfgMode $n")); $btn.MinWidth = $(if ($n -eq 1) { 96 } else { 64 })
        if ($n -gt 2 -and -not $hw.NativeMfg -and -not $hw.MfgUnlockerAvailable) { $btn.IsEnabled = $false }
        if ($n -gt 4 -and ($hw.NativeMfg -or -not $hw.MfgUnlockerAvailable)) { $btn.IsEnabled = $false }
        if ($n -ge 2 -and -not ($hw.IsNvidiaRtx -and $hw.HasStreamline)) { $btn.IsEnabled = $false }
        $segButtons[[string]$n] = $btn; [void]$seg.Children.Add($btn)
    }
    [void]$body.Children.Add($seg)

    $ctl = New-Object System.Windows.Controls.StackPanel; $ctl.Margin = [System.Windows.Thickness]::new(0,6,0,0)
    $toggle = ToggleRow 'useMfgUnlocker' 'Activer MFG-Unlocker au lancement' $(if ($hw.IsTarget3070Profile) { 'Activé en 2× pour le profil RTX 3070 si XeMFG est vérifié; les autres RTX 30 le gardent désactivé par défaut.' } else { 'Nebula Engine charge mfg\MFGUnlocker.dll avec Streamline. Nécessaire pour 3×/4× sur RTX 40 et pour toute DLSS Frame Generation sur RTX 20/30.' }) ([bool]$script:Config.launch.useMfgUnlocker)
    $toggle.Add_Click({ Update-VramGuard })
    if (-not $hw.MfgUnlockerAvailable) { $toggle.IsEnabled = $false }
    [void]$ctl.Children.Add($toggle)
    if ($hw.MfgUnlockerAvailable -and -not $hw.NativeMfg) {
        [void]$ctl.Children.Add((ComboRow 'mfgMultiplier' 'Multiplicateur MFG-Unlocker' 'Nebula Engine s''arrête à 4×; MFG-Unlocker va jusqu''à 6× (5 images générées pour 1 vraie). Demande « DLSS » comme générateur et une Frame Generation de 2× à 4×. Choisis-le avant de lancer : MFG-Unlocker ne garde pas un changement fait en pleine partie.' @(@('Comme la Frame Generation','auto'),@('5× — MFG-Unlocker','5'),@('6× — MFG-Unlocker','6'))))
    }
    $jsonPath = Join-Path $script:CoreRoot 'RTXMFG-Universal.json'
    $jsonText = 'Fichier RTXMFG-Universal.json du moteur : absent (Nebula le crée avec le multiplicateur choisi quand tu appliques les réglages).'
    if (Test-Path -LiteralPath $jsonPath) { try { $j = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json; $jsonText = 'Fichier RTXMFG-Universal.json du moteur : mode ' + [string]$j.mode + ', multiplicateur ' + [string]$j.multiplier + '×. « Appliquer » le synchronise avec le choix du panneau.' } catch { $jsonText = 'Fichier RTXMFG-Universal.json du moteur illisible : vérifie-le avant de le modifier.' } }
    $jt = Txt $jsonText 10 '#8F8072'; $jt.Margin = [System.Windows.Thickness]::new(0,4,0,0); [void]$ctl.Children.Add($jt)
    [void]$body.Children.Add($ctl)

    $script:MfgUi = @{ Pill=$pill; File=$tFile; Card=$tCard; Gen=$tGen; Fg=$tFg; Switch=$tSw; Big=$big; Explain=$explain; Warn=$warn; Seg=$segButtons }
    $p.Child = $body
    return $p
}

# ---------------------------------------------------------------- DLSS 5 -----------------------------------
# The last game where DLSS 5 ran, read from the engine's own log lines (model size, GPU time, pause). Cached per log set.
function Get-Dlss5LastRun {
    $logs = @(Get-ChildItem -LiteralPath $script:LogPath -Filter 'vodka-*.stderr.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 8)
    if ($logs.Count -eq 0) { return $null }
    $key = $logs[0].FullName + '|' + $logs[0].Length
    if ($null -ne $script:Dlss5RunCache -and $script:Dlss5RunCache.Key -eq $key) { return $script:Dlss5RunCache.Value }
    $found = $null
    foreach ($f in $logs) {
        try {
            $made = Select-String -LiteralPath $f.FullName -Pattern 'neural rendering: feature made' -SimpleMatch -List
            if ($null -eq $made) { continue }
            $model = if ($made.Line -match 'model=(\d+x\d+)') { $Matches[1] } else { '?' }
            $times = @(Select-String -LiteralPath $f.FullName -Pattern 'gpu_eval_us=([0-9.]+)' | ForEach-Object { [double]$_.Matches[0].Groups[1].Value })
            $ms = if ($times.Count -gt 0) { ($times | Measure-Object -Average).Average / 1000.0 } else { $null }
            $stopped = $null -ne (Select-String -LiteralPath $f.FullName -Pattern 'neural rendering: paused for|neural rendering: off for the rest' -List)
            $found = [pscustomobject]@{ When=$f.CreationTime; Model=$model; GpuMs=$ms; Stopped=$stopped }
            break
        } catch { }
    }
    $script:Dlss5RunCache = @{ Key=$key; Value=$found }
    return $found
}

function Test-EngineFeature([string]$Variable) {
    $exe = [string]$script:Config.paths.larpExe
    if ([string]::IsNullOrWhiteSpace($exe) -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { return $false }
    $item = Get-Item -LiteralPath $exe; $key = $exe + '|' + $item.Length + '|' + $item.LastWriteTimeUtc.Ticks
    if ($null -eq $script:EngineTextCache -or $script:EngineTextCache.Key -ne $key) {
        $text = ''; try { $text = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($exe)) } catch { }
        $script:EngineTextCache = @{ Key=$key; Text=$text }
    }
    return $script:EngineTextCache.Text.Contains($Variable)
}

function Test-EngineNrTuning {
    return ((Test-EngineFeature 'LARP_NR_LOCAL_TONE') -or (Test-EngineFeature 'neural_rendering_style'))
}

# Engine 0.9+ reads the look of DLSS 5 from settings.ini and no longer reads LARP_NR_LOCAL_TONE; its own default
# (« natural », local tone 0) is the most discreet one. These are the lines for each look of Nebula.
function Get-Dlss5LookLines([string]$Look) {
    switch ($Look) {
        'vivid'    { return [ordered]@{ neural_rendering_style='cinematic'; neural_rendering_strength='100%'; neural_rendering_detail='100%'; neural_rendering_local_tone='100%' } }
        'balanced' { return [ordered]@{ neural_rendering_style='standard'; neural_rendering_strength='100%'; neural_rendering_detail='100%'; neural_rendering_local_tone='50%' } }
        'discreet' { return [ordered]@{ neural_rendering_style='natural'; neural_rendering_strength='100%'; neural_rendering_detail='100%'; neural_rendering_local_tone='0%' } }
        default    { return [ordered]@{ neural_rendering_style='standard'; neural_rendering_strength='100%'; neural_rendering_detail='100%'; neural_rendering_local_tone='100%' } }
    }
}

# DLSS 5 with DLSS Frame Generation: on an RTX 40, engine 0.9+ keeps both at 2x when MFG-Unlocker is not loaded.
# 3x to 6x need MFG-Unlocker, and the engine then pauses DLSS 5 (known GPU hang): that guard is never bypassed.
# Nebula Engine 1.3 holds that guard with MFG-Unlocker loaded too: 2x and DLSS 5 run together, above 2x DLSS 5 waits.
function Test-EngineDlss5Guard { return (Test-EngineFeature 'DLSS 5 paused: this frame generation') }
# RTX 40: the verified MFG-Unlocker is loaded by itself, so that 3x and 4x work from the launcher and from F10.
function Test-MfgAuto {
    if (-not ($script:HardwareProfile.IsRtx40 -and $script:HardwareProfile.MfgUnlockerAvailable)) { return $false }
    $comp = $script:VodkaComponents | Where-Object { $_.Id -eq 'MFG' } | Select-Object -First 1
    try { return ((Get-RuntimeFileState (Join-Path $script:CoreRoot $comp.Path) $comp.Sha) -eq 'vérifié') } catch { return $false }
}
function Test-Dlss5WithFrameGen([string]$Factor,[bool]$Unlocker) {
    if ($script:HardwareProfile.IsRtx50) { return $true }
    $guard = Test-EngineDlss5Guard
    if ($Unlocker -and (-not $guard -or (Get-UiValue 'mfgMultiplier' ([string]$script:Config.launch.mfgMultiplier)) -in @('5','6'))) { return $false }
    if ($Factor -notmatch '^[2-4]x$') { return $true }
    return [bool]($Factor -eq '2x' -and $script:HardwareProfile.IsRtx40 -and ($guard -or (Test-EngineFeature 'neural_rendering_style')))
}

# DLSS 5 on a card of 8 GB or less. Logs of 2026-12-23 (RTX 4060): with the 100 % model the engine turned DLSS 5 off for lack
# of card memory within half a second, and the player saw nothing. Returns only what has to change, for the launch.
function Get-Dlss5Fit([hashtable]$Now,[int]$VramGb) {
    $change = [ordered]@{}
    if ([string]$Now.neural_rendering -ne 'on' -or $VramGb -le 0 -or $VramGb -gt 8) { return $change }
    if ([string]$Now.neural_rendering_scale -notin @('25%','50%','0.25','0.5')) { $change.neural_rendering_scale = '50%' }
    if ([string]$Now.neural_rendering_passes -in @('2x','3x')) { $change.neural_rendering_passes = '1x' }
    if ([string]$Now.neural_rendering_preset -in @('','auto','default')) { $change.neural_rendering_preset = 'B' }
    if ([string]$Now.texture_detail -in @('','full','default')) { $change.texture_detail = '1 level down' }
    return $change
}

# The engine loads NVIDIA's frame generation only at the start; without it F10 can only answer « Restart required ».
# Returns what to do with MFG-Unlocker for this launch: 'keep', 'drop' (DLSS 5 on an RTX 40: native 2x, both work) or
# 'load' (frame generation off: the unlocker is what makes the engine load the module anyway; RTX 40: 3x/4x need it).
# $Guarded: the engine pauses DLSS 5 above 2x by itself. $Fixed: MFG-Unlocker's own 5x/6x, which the engine cannot see.
function Get-FrameGenLoad([bool]$Dlss5,[string]$Factor,[string]$Generator,[bool]$Unlocker,[bool]$UnlockerFile,$Hardware,[bool]$Guarded=$false,[bool]$Fixed=$false) {
    if (-not $Hardware.IsNvidiaRtx -or $Hardware.IsRtx50 -or $Generator -ne 'dlss') { return 'keep' }
    if ($Dlss5 -and -not ($Guarded -and $Hardware.IsRtx40 -and -not ($Unlocker -and $Fixed))) { return $(if ($Hardware.IsRtx40 -and $Unlocker) { 'drop' } else { 'keep' }) }
    if (($Factor -eq 'off' -or $Hardware.IsRtx40) -and -not $Unlocker -and $UnlockerFile) { return 'load' }
    return 'keep'
}

function Set-Dlss5Scale([string]$Scale) {
    if (-not ($script:Controls.ContainsKey('neural_rendering') -and $script:Controls.neural_rendering.IsEnabled)) { Message (Get-NeuralRenderingState).Hint 'DLSS 5' 'Information'; return }
    Select-Combo $script:Controls.neural_rendering 'on'
    Select-Combo $script:Controls.neural_rendering_scale $Scale
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'DLSS 5 activé avec le modèle à ' + $Scale.Replace('%',' %') + '. Rien n''est écrit avant « Appliquer ».' }
    if ($null -ne $script:Dlss5Ui) { Show-Pulse $script:Dlss5Ui.State }
}

# « DLSS 5 visible » for 8 GB RTX cards: the trial profile (Frame Generation and MFG-Unlocker off, textures one
# level down, blurs off) with the model at 50 % instead of 25 %: 4× the pixels for the network, so its changes to
# light, materials and skin show more. Its cost at 50 % is not measured yet on this PC; the session report says.
function Apply-Dlss5VisibleProfile {
    if (-not ($script:Controls.ContainsKey('neural_rendering') -and $script:Controls.neural_rendering.IsEnabled)) { Apply-Dlss5TrialProfile; return }
    Apply-Dlss5TrialProfile
    Select-Combo $script:Controls.neural_rendering_scale '50%'
    # The model's local tone at NVIDIA's own value: the part of DLSS 5 that relights the picture (engine with LARP_NR_LOCAL_TONE).
    if ($script:Controls.ContainsKey('nrLook')) { Select-Combo $script:Controls.nrLook 'nvidia' }
    Update-VramGuard
    $w = [int]$script:HardwareProfile.DisplayWidth; $h = [int]$script:HardwareProfile.DisplayHeight
    $model = if ($w -gt 0) { ([int]($w / 2)).ToString() + '×' + ([int]($h / 2)).ToString() } else { 'moitié de la sortie' }
    $small = if ($w -gt 0) { ([int]($w / 4)).ToString() + '×' + ([int]($h / 4)).ToString() } else { 'un quart' }
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'DLSS 5 visible sélectionné : modèle à 50 % (' + $model + ' au lieu de ' + $small + ' à 25 %), soit 4 fois plus de pixels pour le réseau, et rendu DLSS 5 « Visible » (ton local à la valeur NVIDIA) : l''effet sur l''éclairage, les matières et la peau se voit davantage. Frame Generation et MFG-Unlocker coupés (avec eux, Nebula Engine met DLSS 5 en pause sur RTX 40). Le coût à 50 % n''est pas encore mesuré sur ton PC : le rapport de session le donnera. Rien n''est écrit avant « Appliquer ».' }
    if ($null -ne $script:Dlss5Ui) { Show-Pulse $script:Dlss5Ui.State }
}

# One click for the RTX 4060 family (8 GB): the game at 720p for 1440p, the DLSS 5 model at 50 %, the strongest look and
# NVIDIA's own 2x. Logs of an RTX 4060: this model with the game at 720p ran at about 37 real frames a second (median),
# against 19 with the full model. The engine still pauses DLSS 5 when the card runs out of memory.
function Apply-Rtx4060Profile {
    if (-not ($script:Controls.ContainsKey('neural_rendering') -and $script:Controls.neural_rendering.IsEnabled)) { Apply-Dlss5TrialProfile; return }
    Apply-Dlss5TrialProfile
    $set = { param($k,$v) if ($script:Controls.ContainsKey($k) -and $script:Controls[$k] -is [System.Windows.Controls.ComboBox] -and $script:Controls[$k].IsEnabled) { Select-Combo $script:Controls[$k] $v } }
    & $set 'upscaler_mode' 'performance'
    & $set 'neural_rendering_scale' '50%'
    & $set 'nrLook' 'vivid'
    $fgText = 'Frame Generation coupée'
    if ([bool]$script:HardwareProfile.HasStreamline -and (Test-Dlss5WithFrameGen '2x' $false)) {
        & $set 'frame_generator' 'dlss'
        & $set 'frame_generation' '2x'
        $fgText = 'Frame Generation NVIDIA en 2×'
    }
    Update-VramGuard
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Mode RTX 4060 sélectionné : DLSS 5 à 50 % avec le rendu « Très visible », DLSS Performance, ' + $fgText + ', MFG-Unlocker coupé (avec 3× à 6×, le moteur met DLSS 5 en pause), textures 1 niveau en moins pour la mémoire vidéo, flous coupés. Rien n''est écrit avant « Appliquer ».' }
    if ($null -ne $script:Dlss5Ui) { Show-Pulse $script:Dlss5Ui.State }
}

function Update-Dlss5Card {
    if ($null -eq $script:Dlss5Ui -or $script:CurrentPage -ne 'graphics') { return }
    $ui = $script:Dlss5Ui
    $on = (Get-UiValue 'neural_rendering' 'default') -eq 'on'
    $scale = Get-UiValue 'neural_rendering_scale' 'default'; if ($scale -eq 'default') { $scale = '100%' }
    if (-not $ui.Ready) { Set-Chip $ui.State.Tag 'NON DISPONIBLE' '#F87171' }
    elseif ($on) { Set-Chip $ui.State.Tag ('ACTIVÉ  •  MODÈLE ' + $scale.Replace('%',' %')) '#4ADE80' }
    else { Set-Chip $ui.State.Tag 'DÉSACTIVÉ' '#FBBF24' }
    foreach ($k in @($ui.Seg.Keys)) {
        $sel = $on -and $k -eq $scale
        $ui.Seg[$k].BorderBrush = $(if ($sel) { Get-UiTint '#FB923C' 255 } else { Get-UiTint '#FB923C' 50 })
        $ui.Seg[$k].Background = $(if ($sel) { Get-UiTint '#F97316' 70 } else { [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromArgb(200,28,20,15)) })
    }
    $fg = Get-UiValue 'frame_generation' ([string]$script:Ini['frame_generation'])
    $mfgOn = $script:Controls.ContainsKey('useMfgUnlocker') -and [bool]$script:Controls.useMfgUnlocker.IsChecked
    $clash = $on -and -not (Test-Dlss5WithFrameGen $fg $mfgOn)
    $ui.Warn.Text = $(if ($clash) { 'Attention : Frame Generation ' + $(if ($mfgOn) { 'ou MFG-Unlocker ' } else { '' }) + 'activé en même temps. Sur RTX 20/30/40, Nebula Engine met alors DLSS 5 en pause : l''effet ne se verra pas. Sur RTX 40, 2× marche avec DLSS 5.' } else { '' })
    $ui.Warn.Visibility = $(if ($clash) { 'Visible' } else { 'Collapsed' })
}

function New-Dlss5Panel {
    $hw = $script:HardwareProfile
    $nr = Get-NeuralRenderingState
    $p = Panel 20; $body = New-Object System.Windows.Controls.StackPanel
    $head = New-Object System.Windows.Controls.Grid
    $hc0 = New-Object System.Windows.Controls.ColumnDefinition; $hc0.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
    $hc1 = New-Object System.Windows.Controls.ColumnDefinition; $hc1.Width = [System.Windows.GridLength]::Auto
    [void]$head.ColumnDefinitions.Add($hc0); [void]$head.ColumnDefinitions.Add($hc1)
    [void]$head.Children.Add((Section 'DLSS 5  •  NEURAL RENDERING' 'Le réseau neuronal de NVIDIA retouche l''image finale (éclairage, matières, peau). Expérimental dans Nebula Engine. Plus le modèle est grand, plus l''effet se voit, et plus il coûte.'))
    $state = New-StateTile 'SÉLECTION ACTUELLE' '…' '#FBBF24'; $state.Margin = [System.Windows.Thickness]::new(0)
    [System.Windows.Controls.Grid]::SetColumn($state,1); [void]$head.Children.Add($state)
    [void]$body.Children.Add($head)

    $info = New-Object System.Windows.Controls.WrapPanel; $info.Margin = [System.Windows.Thickness]::new(0,4,0,6)
    [void]$info.Children.Add((New-StateTile 'DISPONIBILITÉ' $(if ($nr.Ready) { if ($hw.IsRtx50) { 'PRÊT (MODÈLE SIGNÉ NVIDIA)' } else { 'PRÊT (OPENNR, VÉRIFIÉ SHA-256)' } } else { 'PAS PRÊT' }) $(if ($nr.Ready) { '#4ADE80' } else { '#F87171' })))
    $last = $null; try { $last = Get-Dlss5LastRun } catch { }
    if ($null -ne $last) {
        $lastText = $last.When.ToString('dd/MM HH:mm') + '  •  ' + $last.Model + $(if ($null -ne $last.GpuMs) { '  •  ' + $last.GpuMs.ToString('0.0',[Globalization.CultureInfo]::GetCultureInfo('fr-FR')) + ' ms GPU' } else { '' }) + $(if ($last.Stopped) { '  •  MIS EN PAUSE' } else { '  •  A TENU' })
        [void]$info.Children.Add((New-StateTile 'DERNIÈRE PARTIE AVEC DLSS 5 (JOURNAL Nebula Engine)' $lastText $(if ($last.Stopped) { '#FBBF24' } else { '#4ADE80' })))
    } else { [void]$info.Children.Add((New-StateTile 'DERNIÈRE PARTIE AVEC DLSS 5' 'AUCUNE DANS LES 8 DERNIERS JOURNAUX' '#A8968A')) }
    [void]$body.Children.Add($info)
    if (-not $nr.Ready) { $why = Txt $nr.Hint 10.5 '#BCA99A'; $why.Margin = [System.Windows.Thickness]::new(0,0,0,8); [void]$body.Children.Add($why) }

    $cap = Txt 'TAILLE DU MODÈLE (la sortie reste à la taille de l''écran)' 9.5 '#A8968A' 'Bold'; $cap.Margin = [System.Windows.Thickness]::new(0,4,0,6); [void]$body.Children.Add($cap)
    $seg = New-Object System.Windows.Controls.WrapPanel; $segButtons = [ordered]@{}
    $w = [int]$hw.DisplayWidth; $h = [int]$hw.DisplayHeight
    $small = ([int]$hw.VramGb -gt 0 -and [int]$hw.VramGb -le 8)
    foreach ($pair in @(@('25%',0.25,'le plus sûr'),@('50%',0.5,'effet bien visible'),@('75%',0.75,'très lourd'),@('100%',1.0,'le plus lourd'))) {
        $st = New-Object System.Windows.Controls.StackPanel
        [void]$st.Children.Add((Txt ($pair[0].Replace('%',' %')) 14 '#FFF4E8' 'SemiBold'))
        if ($w -gt 0) { [void]$st.Children.Add((Txt (([int]($w * $pair[1])).ToString() + '×' + ([int]($h * $pair[1])).ToString()) 9.5 '#BCA99A')) }
        $tagText = [string]$pair[2]; if ($small -and $pair[0] -in @('75%','100%')) { $tagText = 'déconseillé sur ' + [int]$hw.VramGb + ' Go' }
        [void]$st.Children.Add((Txt $tagText 9.5 '#FB923C' 'Bold'))
        $btn = Button '' ([scriptblock]::Create("Set-Dlss5Scale '" + $pair[0] + "'")); $btn.Content = $st; $btn.Width = 132; $btn.Padding = [System.Windows.Thickness]::new(12,9,12,9); $btn.HorizontalContentAlignment = 'Left'
        if (-not $nr.Ready) { $btn.IsEnabled = $false }
        $segButtons[$pair[0]] = $btn; [void]$seg.Children.Add($btn)
    }
    [void]$body.Children.Add($seg)
    if ($hw.IsNvidiaRtx -and $small) {
        $tip = Txt ('Sur ta ' + $hw.GpuName + ' (' + [int]$hw.VramGb + ' Go) : 25 % est le réglage qui a tenu dans tes parties; 50 % rend l''effet nettement plus visible (4 fois plus de pixels pour le réseau) pour un coût GPU plus élevé, à vérifier dans le rapport de session. 100 % a donné 6 à 9 vraies images par seconde en 1440p sur une RTX 4060.') 10.5 '#E9DCCF'
        $tip.Margin = [System.Windows.Thickness]::new(0,2,0,8); [void]$body.Children.Add($tip)
    }
    $engineTunes = Test-EngineNrTuning
    $lookHint = 'Force du « ton local » du modèle DLSS 5 : c''est elle qui retouche la lumière et les contrastes par zone. Nebula Engine Beta utilise 1, la valeur par défaut du kit NVIDIA (l''ancien moteur mettait 0, effet discret). Plus haut = effet DLSS 5 plus visible, image plus éloignée de l''étalonnage d''origine du jeu.'
    if (-not $engineTunes) { $lookHint = 'Le moteur utilisé ne lit pas encore ce réglage (il faut le moteur Nebula avec réglage DLSS 5) : il est enregistré mais sans effet pour l''instant. ' + $lookHint }
    [void]$body.Children.Add((ComboRow 'nrLook' 'Rendu DLSS 5' $lookHint @(@('Très visible (cinéma)','vivid'),@('Visible (valeur NVIDIA, par défaut)','nvidia'),@('Équilibré (ton local 0,5)','balanced'),@('Discret (ancien rendu)','discreet'))))
    $warn = Txt '' 11 '#F87171' 'SemiBold'; $warn.Margin = [System.Windows.Thickness]::new(0,0,0,8); [void]$body.Children.Add($warn)
    $actions = New-Object System.Windows.Controls.WrapPanel
    if ($hw.IsNvidiaRtx -and [int]$hw.VramGb -gt 0 -and [int]$hw.VramGb -lt 16) {
        [void]$actions.Children.Add((Button 'PROFIL DLSS 5 VISIBLE (MODÈLE 50 %)' { Apply-Dlss5VisibleProfile } $true))
        [void]$actions.Children.Add((Button 'PROFIL ESSAI DLSS 5 (MODÈLE 25 %)' { Apply-Dlss5TrialProfile }))
    }
    if ($hw.IsNvidiaRtx -and -not $nr.Ready -and $nr.Hint -like '*bouton ci-dessous*') {
        $pkg = if ($hw.IsRtx50) { 'dlss-nr' } else { 'dlss-nr-compat' }
        [void]$actions.Children.Add((Button 'INSTALLER DLSS 5 (NEURAL RENDERING)' ([scriptblock]::Create("Install-VodkaRuntime '$pkg'")) $true))
    }
    if ($actions.Children.Count -gt 0) { [void]$body.Children.Add($actions) }
    $script:Dlss5Ui = @{ State=$state; Seg=$segButtons; Warn=$warn; Ready=[bool]$nr.Ready }
    $p.Child = $body
    return $p
}

# ---------------------------------------------------------------- Compatibility ----------------------------
# What this PC can really use, from the detected card and the runtime files the engine has (SHA-256 checked).
function New-CompatibilityPanel {
    $hw = $script:HardwareProfile
    $comp = @{}; foreach ($c in $script:VodkaComponents) { $comp[$c.Id] = $c }
    $state = { param($id) if (-not $comp.ContainsKey($id)) { return 'absent' }; try { Get-RuntimeFileState (Join-Path $script:CoreRoot $comp[$id].Path) $comp[$id].Sha } catch { 'absent' } }
    $rows = New-Object System.Collections.Generic.List[object]
    $dlss = & $state 'DLSS'
    [void]$rows.Add(@('DLSS Super Resolution / DLAA', $(if ($hw.IsNvidiaRtx -and $dlss -ne 'absent') { 'ok' } elseif ($hw.IsNvidiaRtx) { 'partial' } else { 'no' }), $(if ($hw.IsNvidiaRtx -and $dlss -ne 'absent') { 'Compatible. Fichier ' + $dlss + '.' } elseif ($hw.IsNvidiaRtx) { 'Carte compatible, fichier nvngx_dlss.dll absent (Outils > runtimes).' } else { 'Demande une NVIDIA RTX.' })))
    $rr = & $state 'DLSSRR'
    [void]$rows.Add(@('DLSS Ray Reconstruction', $(if ($hw.IsNvidiaRtx -and $rr -ne 'absent') { 'ok' } elseif ($hw.IsNvidiaRtx) { 'partial' } else { 'no' }), $(if ($hw.IsNvidiaRtx -and $rr -ne 'absent') { 'Compatible. Coûte de la VRAM : déconseillé sur 8 Go.' } elseif ($hw.IsNvidiaRtx) { 'Carte compatible, nvngx_dlssd.dll absent.' } else { 'Demande une NVIDIA RTX.' })))
    $fg2 = if ($hw.HasStreamline -and ($hw.IsRtx40 -or $hw.IsRtx50)) { 'ok' } elseif ($hw.HasStreamline -and $hw.MfgUnlockerAvailable) { 'partial' } else { 'no' }
    [void]$rows.Add(@('DLSS Frame Generation 2×', $fg2, $(switch ($fg2) { 'ok' { 'Officiel NVIDIA sur ta carte.' } 'partial' { 'Via MFG-Unlocker (non officiel) sur RTX 20/30.' } default { 'Pas de DLSS Frame Generation ici (FSR / XeSS 2× possibles).' } })))
    $mfg = if ($hw.HasStreamline -and $hw.NativeMfg) { 'ok' } elseif ($hw.HasStreamline -and $hw.MfgUnlockerAvailable) { 'partial' } else { 'no' }
    [void]$rows.Add(@('Multi Frame Generation 3× / 4×', $mfg, $(switch ($mfg) { 'ok' { 'Natif sur RTX 50.' } 'partial' { 'Via MFG-Unlocker uniquement (tiers, non officiel NVIDIA).' } default { 'Indisponible sur ce PC.' } })))
    $m56 = if ($hw.HasStreamline -and $hw.MfgUnlockerAvailable -and -not $hw.NativeMfg) { 'partial' } else { 'no' }
    [void]$rows.Add(@('Frame Generation 5× / 6×', $m56, $(if ($m56 -eq 'partial') { 'MFG-Unlocker seulement. Beaucoup d''images générées : artefacts plus visibles.' } else { 'Indisponible sur ce PC.' })))
    $nr = Get-NeuralRenderingState
    [void]$rows.Add(@('DLSS 5 Neural Rendering', $(if ($nr.Ready -and $hw.IsRtx50) { 'ok' } elseif ($nr.Ready) { 'partial' } else { 'no' }), $(if ($nr.Ready -and $hw.IsRtx50) { 'Modèle signé NVIDIA. Expérimental.' } elseif ($nr.Ready) { 'Via le chargeur openNR de Nebula Engine (expérimental). Pas avec la Frame Generation.' } else { $nr.Hint })))
    [void]$rows.Add(@('NVIDIA Reflex', $(if ($hw.IsNvidiaRtx) { 'ok' } else { 'no' }), $(if ($hw.IsNvidiaRtx) { 'Compatible.' } else { 'Demande une NVIDIA RTX.' })))
    $fw = $null; try { $fw = Get-FrameWarpState } catch { }
    if ($null -ne $fw) { [void]$rows.Add(@('Reflex 2 Frame Warp', $(if ($fw.Ready) { 'partial' } else { 'no' }), $(if ($fw.Ready) { 'Prêt (expérimental dans Nebula Engine).' } else { [string]$fw.Hint }))) }
    $fsr = & $state 'FSR'; $xess = & $state 'XeSS'
    [void]$rows.Add(@('AMD FSR (upscaler et FG 2×)', $(if ($fsr -ne 'absent') { 'ok' } else { 'no' }), $(if ($fsr -ne 'absent') { 'Disponible sur toute carte.' } else { 'Fichier FSR absent (Outils > runtimes).' })))
    [void]$rows.Add(@('Intel XeSS (upscaler)', $(if ($xess -ne 'absent') { 'ok' } else { 'no' }), $(if ($xess -ne 'absent') { 'Disponible sur toute carte.' } else { 'Fichier XeSS absent (Outils > runtimes).' })))

    $p = Panel 20; $body = New-Object System.Windows.Controls.StackPanel
    [void]$body.Children.Add((Section 'COMPATIBILITÉ DE TA CONFIGURATION' ($hw.GpuName + '  •  ' + [string]$hw.VramGb + ' Go de VRAM  •  pilote ' + [string]$hw.DriverVersion + '  •  écran ' + [string]$hw.DisplayWidth + '×' + [string]$hw.DisplayHeight + '  •  ' + [string]$hw.CpuName + '. Calculé d''après ta carte et les fichiers que Nebula Engine a vraiment.')))
    $grid = New-Object System.Windows.Controls.Primitives.UniformGrid; $grid.Columns = 2
    foreach ($r in $rows) {
        $row = New-Object System.Windows.Controls.Grid; $row.Margin = [System.Windows.Thickness]::new(0,0,14,8)
        $a = New-Object System.Windows.Controls.ColumnDefinition; $a.Width = [System.Windows.GridLength]::Auto
        $b = New-Object System.Windows.Controls.ColumnDefinition; $b.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
        [void]$row.ColumnDefinitions.Add($a); [void]$row.ColumnDefinitions.Add($b)
        $color = switch ($r[1]) { 'ok' { '#4ADE80' } 'partial' { '#FBBF24' } default { '#F87171' } }
        $code = switch ($r[1]) { 'ok' { 'E73E' } 'partial' { 'E7BA' } default { 'E711' } }
        $ic = New-IconTile $code $color 28; $ic.Margin = [System.Windows.Thickness]::new(0,1,10,0); $ic.VerticalAlignment = 'Top'; [void]$row.Children.Add($ic)
        $tx = New-Object System.Windows.Controls.StackPanel
        [void]$tx.Children.Add((Txt $r[0] 12 '#FFF4E8' 'SemiBold')); [void]$tx.Children.Add((Txt $r[2] 10 '#A8968A'))
        [System.Windows.Controls.Grid]::SetColumn($tx,1); [void]$row.Children.Add($tx)
        [void]$grid.Children.Add($row)
    }
    [void]$body.Children.Add($grid)
    $legend = Txt 'Vert : officiel et prêt.  Orange : possible via un module tiers ou expérimental.  Rouge : pas sur ce PC.' 9.5 '#8F8072'; $legend.Margin = [System.Windows.Thickness]::new(0,4,0,0); [void]$body.Children.Add($legend)
    $p.Child = $body
    return $p
}

# Ember on/off switch for every ToggleRow (still a CheckBox: IsChecked, Click and saving are unchanged).
function Get-EmberSwitchTemplate {
    if ($null -eq $script:EmberSwitchTemplate) {
        $x = @'
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="{x:Type CheckBox}">
  <Grid Background="Transparent">
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <ContentPresenter VerticalAlignment="Center" Margin="0,0,16,0"/>
    <Border x:Name="Track" Grid.Column="1" Width="46" Height="25" CornerRadius="12.5" Background="#2B211A" BorderBrush="#4D3B2E" BorderThickness="1" VerticalAlignment="Center">
      <Ellipse x:Name="Knob" Width="17" Height="17" Fill="#A8968A" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="3,0,0,0">
        <Ellipse.RenderTransform><TranslateTransform x:Name="KnobShift" X="0"/></Ellipse.RenderTransform>
      </Ellipse>
    </Border>
  </Grid>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Track" Property="BorderBrush" Value="#FB923C"/></Trigger>
    <Trigger Property="IsChecked" Value="True">
      <Trigger.EnterActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetName="KnobShift" Storyboard.TargetProperty="X" To="21" Duration="0:0:0.16"/></Storyboard></BeginStoryboard></Trigger.EnterActions>
      <Trigger.ExitActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetName="KnobShift" Storyboard.TargetProperty="X" To="0" Duration="0:0:0.16"/></Storyboard></BeginStoryboard></Trigger.ExitActions>
      <Setter TargetName="Track" Property="Background" Value="#F97316"/>
      <Setter TargetName="Track" Property="BorderBrush" Value="#FDBA74"/>
      <Setter TargetName="Knob" Property="Fill" Value="#1A0C02"/>
    </Trigger>
    <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
'@
        if ($script:UiTheme -ne 'ember') { foreach ($pair in @(@('#2B211A','#2A2A30'),@('#4D3B2E','#3A374B'),@('#A8968A','#A19FB0'),@('#FB923C','#8B6CFF'),@('#F97316','#8155F5'),@('#FDBA74','#9D7BFF'),@('#1A0C02','#FFFFFF'))) { $x = $x.Replace($pair[0],$pair[1]) } }
        $script:EmberSwitchTemplate = [System.Windows.Markup.XamlReader]::Parse($x)
    }
    return $script:EmberSwitchTemplate
}

function Page-Graphics {
    [void]$script:Stack.Children.Add((Header 'CONFIGURATION / PRÉSETS' 'Image & performances' ('Chaque option ci-dessous est lue par le moteur ' + $script:EngineName + ' ' + $script:VodkaVersion + '. Rien n''est écrit avant « Appliquer », et une copie de sécurité est faite à chaque fois.')))

    # Status first: what the game really uses right now, and what it ignores.
    $invalid = Get-InvalidVodkaSettings
    $state=Panel 16; $stateBody=New-Object System.Windows.Controls.StackPanel
    if ($invalid.Count -gt 0) {
        $state.BorderBrush=Brush '#FF9D8F'
        [void]$stateBody.Children.Add((Txt 'VALEURS QUE Nebula Engine IGNORERAIT • CONVERTIES PAR NEBULA' 12 '#FFD18D' 'Bold'))
        [void]$stateBody.Children.Add((Txt ('Dans le fichier : ' + ($invalid -join ' • ')) 10 '#F3F6FA'))
        if ([string]$script:Ini.upscaler -and -not (Test-VodkaValue 'upscaler' ([string]$script:Ini.upscaler))) { [void]$stateBody.Children.Add((Txt ('Avant Nebula 1.3.8, le DLSS / FSR n''était donc pas actif. Maintenant Nebula lance le jeu avec l''équivalent valide, déjà sélectionné ci-dessous (' + [string](Get-LegacyConversion $script:Ini).Edits.upscaler + ') : « Appliquer » ou « Convertir » sur l''accueil l''écrit dans le fichier.') 10 '#FFD18D' 'SemiBold')) }
    } else {
        [void]$stateBody.Children.Add((Txt 'FICHIER DE RÉGLAGES VALIDE' 12 '#6FE0C8' 'Bold'))
        [void]$stateBody.Children.Add((Txt ('Toutes les valeurs du fichier sont acceptées par ' + $script:EngineName + ' ' + $script:VodkaVersion + '.') 10 '#B2BECE'))
    }
    [void]$stateBody.Children.Add((Txt ('Fichier lu par le jeu quand Nebula le lance : ' + $script:SettingsPath) 9 '#7F8DA2'))
    if ($script:DataDirDiverges) { [void]$stateBody.Children.Add((Txt ('Attention : le launcher Nebula Engine officiel utilise un autre dossier (' + $script:VodkaLauncherDataDir + '). Voir Outils > Dossier de données.') 10 '#FFD18D' 'SemiBold')) }
    $state.Child=$stateBody; [void]$script:Stack.Children.Add($state)

    $profileBar=New-Object System.Windows.Controls.WrapPanel
    [void]$profileBar.Children.Add((Txt 'PROFILS ENREGISTRÉS' 10 '#A6B7C7' 'Bold'))
    $profileCombo=New-Object System.Windows.Controls.ComboBox; $profileCombo.Width=250; $profileCombo.Height=34; $profileCombo.Margin=[System.Windows.Thickness]::new(14,0,8,10)
    $profileCombo.Background=Brush '#0B1421'; $profileCombo.Foreground=Brush '#E8F0F7'; $profileCombo.BorderBrush=Brush '#34485C'
    $profileCombo = Set-DarkCombo $profileCombo
    $none=New-Object System.Windows.Controls.ComboBoxItem; $none.Content='Choisir un profil'; $none.Tag=''; $none=Style-ComboItem $none; [void]$profileCombo.Items.Add($none)
    if(Test-Path $script:ProfilePath) { try { foreach($p in @(Get-Content $script:ProfilePath -Raw | ConvertFrom-Json)) { $it=New-Object System.Windows.Controls.ComboBoxItem; $it.Content=$p.name; $it.Tag=$p; $it=Style-ComboItem $it; [void]$profileCombo.Items.Add($it) } } catch {} }
    $profileCombo.SelectedIndex=0
    $profileCombo.Add_SelectionChanged(({ if($null -ne $profileCombo.SelectedItem -and $profileCombo.SelectedItem.Tag -isnot [string]) { foreach($prop in $profileCombo.SelectedItem.Tag.values.PSObject.Properties) { $name=$prop.Name; if($name -eq 'ray_tracing'){continue}; if($script:Controls.ContainsKey($name)) { if($script:Controls[$name] -is [System.Windows.Controls.ComboBox]) { Select-Combo $script:Controls[$name] ([string]$prop.Value) } elseif($script:Controls[$name] -is [System.Windows.Controls.CheckBox]) { $script:Controls[$name].IsChecked=[bool]$prop.Value } } }; Update-VramGuard } }).GetNewClosure())
    $script:Controls['profile']=$profileCombo
    [void]$profileBar.Children.Add($profileCombo); [void]$profileBar.Children.Add((Button 'ENREGISTRER CE PROFIL' { Save-Profile }))
    [void]$script:Stack.Children.Add($profileBar)

    $quickPresets=Panel 14; $quickBody=New-Object System.Windows.Controls.StackPanel
    [void]$quickBody.Children.Add((Section 'PROFILS ADAPTÉS À TON PC' 'Un clic règle les contrôles ci-dessous; rien n''est écrit avant « Appliquer ».'))
    [void]$quickBody.Children.Add((Txt ('Calculés pour ' + $script:HardwareProfile.GpuName + ' (' + [string]$script:HardwareProfile.VramGb + ' Go) et un écran ' + [string]$script:HardwareProfile.DisplayWidth + '×' + [string]$script:HardwareProfile.DisplayHeight + '. Sortie à la taille de l''écran + DLSS : plus net qu''une sortie 1080p étirée. Tous coupent flou de mouvement, profondeur de champ et mirage.') 10 '#A8B7C6'))
    $hwP = $script:HardwareProfile; $vramP = [int]$hwP.VramGb
    $smallP = ($vramP -gt 0 -and $vramP -le 8)
    $quickButtons=New-Object System.Windows.Controls.WrapPanel; $quickButtons.Margin=[System.Windows.Thickness]::new(0,10,0,0)
    [void]$quickButtons.Children.Add((New-PresetCard 'ÉCONOMIE' 'Le plus de FPS : upscaler plus agressif, textures et reflets baissés, distance de dessin 80 %, foule et trafic 65 %.' 'FPS ▲▲▲   IMAGE ▲' { Apply-GraphicsPreset 'Économie' }))
    [void]$quickButtons.Children.Add((New-PresetCard 'PERFORMANCES' 'Reflets bas, distance 80 %, foule 75 %. Ajoute la Frame Generation DLSS 2× sur RTX 40/50.' 'FPS ▲▲▲   IMAGE ▲▲' { Apply-GraphicsPreset 'Performances' }))
    [void]$quickButtons.Children.Add((New-PresetCard 'ÉQUILIBRÉ' ('DLSS Qualité, distance 90 %, foule 85 %, sans flous.' + $(if ($smallP) { ' Textures un niveau plus bas pour ' + $vramP + ' Go.' } else { '' })) 'FPS ▲▲   IMAGE ▲▲' { Apply-GraphicsPreset 'Équilibré' } $(if (-not ($hwP.IsNvidiaRtx -and $smallP)) { 'RECOMMANDÉ POUR TA CARTE' } else { '' })))
    [void]$quickButtons.Children.Add((New-PresetCard 'QUALITÉ' ('Reflets hauts, distance, foule et trafic à 100 %, textures filtrées en 16×.' + $(if ($smallP) { '' } else { ' Ray Reconstruction sur RTX.' })) 'FPS ▲▲   IMAGE ▲▲▲' { Apply-GraphicsPreset 'Qualité' }))
    [void]$quickButtons.Children.Add((New-PresetCard 'QUALITÉ MAX' ('Le plus beau que ta carte tient' + $(if ($smallP) { ' : DLSS Qualité, Ray Reconstruction sur RTX.' } else { ' : rendu natif (DLAA), reflets ultra, Ray Reconstruction sur RTX.' })) 'FPS ▲   IMAGE ▲▲▲▲' { Apply-GraphicsPreset 'Qualité maximale' }))
    [void]$quickBody.Children.Add($quickButtons)
    $specialCap = Txt 'PROFILS SPÉCIAUX' 10 '#A8968A' 'Bold'; $specialCap.Margin=[System.Windows.Thickness]::new(0,6,0,8); [void]$quickBody.Children.Add($specialCap)
    $quickButtons=New-Object System.Windows.Controls.WrapPanel
    if ($hwP.IsNvidiaRtx -and $smallP) { [void]$quickButtons.Children.Add((New-PresetCard ('NET + FLUIDE ' + $vramP + ' GO') 'DLSS Qualité, netteté RCAS, Reflex activé, réserve VRAM de 1 Go, Frame Generation limitée à 2×, sans DLSS 5 ni Ray Reconstruction.' 'FPS ▲▲   IMAGE ▲▲▲' { Apply-SharpFluidProfile } 'RECOMMANDÉ POUR TA CARTE')) }
    if ([string]$hwP.GpuName -match '(?i)RTX\s*4060') { [void]$quickButtons.Children.Add((New-PresetCard 'MODE RTX 4060' 'DLSS 5 bien visible à 50 %, DLSS Performance et Frame Generation NVIDIA 2× ensemble, réglés pour 8 Go.' 'DLSS 5 ▲▲▲   FLUIDITÉ ▲▲' { Apply-Rtx4060Profile } 'NOUVEAU' '#78E0D3')) }
    if ($hwP.IsNvidiaRtx -and $vramP -gt 0 -and $vramP -lt 16) { [void]$quickButtons.Children.Add((New-PresetCard 'DLSS 5 VISIBLE (50 %)' 'Le vrai DLSS 5 de Nebula Engine avec un modèle de 4 fois plus de pixels que l''essai à 25 %. Frame Generation et MFG-Unlocker coupés.' 'EFFET ▲▲▲   FPS ▼' { Apply-Dlss5VisibleProfile } 'NOUVEAU' '#FB923C')) }
    if ($hwP.IsNvidiaRtx -and $vramP -gt 0 -and $vramP -lt 16) { [void]$quickButtons.Children.Add((New-PresetCard ('ESSAI DLSS 5 (25 %)') 'DLSS 5 avec le plus petit modèle : effet léger, le réglage qui a tenu sur 8 Go.' 'EFFET ▲   FPS ▼' { Apply-Dlss5TrialProfile })) }
    if ($hwP.IsNvidiaRtx) { [void]$quickButtons.Children.Add((New-PresetCard 'DLSS 5 + FPS' 'Un clic : installe DLSS 5 s''il manque puis règle tout. Sous 16 Go, Nebula te propose une image nette sans DLSS 5.' 'AUTOMATIQUE' { Start-Dlss5Graphics })) }
    [void]$quickButtons.Children.Add((New-PresetCard 'IMAGE NETTE' 'Coupe flou de mouvement, profondeur de champ, mirage de chaleur et vignettes; netteté RCAS et textures nettes sous DLSS.' 'NETTETÉ ▲▲▲' { Apply-SharpImage }))
    if ($smallP) { [void]$quickButtons.Children.Add((New-PresetCard ('GARDE-FOU ' + $vramP + ' GO') 'Textures un niveau plus bas, sortie limitée à ton écran, sans Ray Reconstruction ni DLSS 5, réserve VRAM de 1 Go.' 'VRAM ▼▼' { Apply-SmallVramGuard })) }
    [void]$quickBody.Children.Add($quickButtons)
    $script:Controls['presetStatus']=Txt 'Les profils changent seulement les contrôles ci-dessous. « Appliquer » écrit les fichiers après une copie de sécurité.' 10 '#91A5B8'
    [void]$quickBody.Children.Add($script:Controls['presetStatus'])
    $quickPresets.Child=$quickBody; [void]$script:Stack.Children.Add($quickPresets)
    [void]$script:Stack.Children.Add((New-CompatibilityPanel))

    $memoryCard=Panel 14; $memoryBody=New-Object System.Windows.Controls.StackPanel
    [void]$memoryBody.Children.Add((Txt 'GARDE-FOU VRAM • ESTIMATION EN DIRECT' 12 '#60DFCE' 'Bold'))
    $script:Controls['vramFitText']=Txt '' 13 '#F0F5F9' 'SemiBold'
    [void]$memoryBody.Children.Add($script:Controls['vramFitText'])
    $fitTrack=New-Object System.Windows.Controls.Grid; $fitTrack.Height=12; $fitTrack.Margin=[System.Windows.Thickness]::new(0,7,0,6)
    $script:Controls['vramFitBar']=New-Object System.Windows.Controls.Grid
    $script:Controls['vramFitMark']=New-Object System.Windows.Controls.Grid; $script:Controls['vramFitMark'].Margin=[System.Windows.Thickness]::new(0,-2,0,-2)
    [void]$fitTrack.Children.Add($script:Controls['vramFitBar']); [void]$fitTrack.Children.Add($script:Controls['vramFitMark'])
    [void]$memoryBody.Children.Add($fitTrack)
    $script:Controls['vramFitLegend']=Txt '' 10 '#A8B7C6'
    [void]$memoryBody.Children.Add($script:Controls['vramFitLegend'])
    $script:Controls['vramFitHint']=Txt '' 10 '#D0D9E5'
    [void]$memoryBody.Children.Add($script:Controls['vramFitHint'])
    $fitButtons=New-Object System.Windows.Controls.WrapPanel; $fitButtons.Margin=[System.Windows.Thickness]::new(0,6,0,4)
    $script:Controls['vramFitTrim']=Button 'AJUSTER POUR TENIR EN VRAM' { Invoke-VramTrim } $true
    $script:Controls['vramFitUndo']=Button 'ANNULER L''AJUSTEMENT' { Undo-VramTrim }
    [void]$fitButtons.Children.Add($script:Controls['vramFitTrim']); [void]$fitButtons.Children.Add($script:Controls['vramFitUndo'])
    [void]$memoryBody.Children.Add($fitButtons)
    [void]$memoryBody.Children.Add((Txt ('Estimation du launcher ' + $script:EngineName + ' ' + $script:VodkaVersion + ' : chaque réglage lourd coûte un nombre fixe de Go (base console, taille de sortie, Ray Reconstruction, DLSS 5, Frame Generation, Frame Warp, mode DLSS), comparé à 88 % de la mémoire de la carte. Le détail par facteur suit.') 10 '#8596A8'))
    $script:Controls['vramGuardText']=Txt '' 12 '#F0F5F9' 'SemiBold'
    $script:Controls['vramGuardNotes']=Txt '' 10 '#B2BECE'
    [void]$memoryBody.Children.Add($script:Controls['vramGuardText'])
    [void]$memoryBody.Children.Add($script:Controls['vramGuardNotes'])
    [void]$memoryBody.Children.Add((Txt 'Comment c''est calculé : Nebula additionne les facteurs lourds choisis (taille de sortie, DLAA, ray tracing matériel, textures complètes, Frame Generation, Ray Reconstruction, reflets ultra) et les compare à la VRAM détectée. C''est une estimation, pas une mesure : Nebula Engine n''a pas de plafond VRAM et Nebula ne promet aucune économie chiffrée. La mesure réelle est dans le panneau F9 en jeu (et le panneau Zenix sur Insert).' 9 '#8294A7'))
    $memoryCard.Child=$memoryBody; [void]$script:Stack.Children.Add($memoryCard)

    $grid=New-Object System.Windows.Controls.Grid; $c1=New-Object System.Windows.Controls.ColumnDefinition; $c2=New-Object System.Windows.Controls.ColumnDefinition; $c1.Width=[System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star); $c2.Width=$c1.Width; [void]$grid.ColumnDefinitions.Add($c1); [void]$grid.ColumnDefinitions.Add($c2)
    $left=Panel 20; $l=New-Object System.Windows.Controls.StackPanel
    $screen=New-Object System.Windows.Controls.StackPanel; $screen.Margin=[System.Windows.Thickness]::new(0,18,0,0); [void]$screen.Children.Add((Section 'ÉCRAN ET HDR' 'Fenêtre, luminosité HDR et champ de vision.'))
    [void]$l.Children.Add((Section 'RENDU / NETTETÉ' 'Taille de sortie, upscaler et modèle DLSS.'))
    [void]$l.Children.Add((ComboRow 'console' 'Profil console' ('Profil actuellement enregistré : ' + [string]$script:Config.launch.console + '. Series S est la référence testée par Nebula Engine.') @(@('Series S','series-s'),@('Series X','series-x'))))
    [void]$l.Children.Add((ComboRow 'resolution' 'Résolution de sortie' 'Avec Ultrawide activé, Nebula Engine utilise la taille de l''écran. Une sortie plus grande que l''écran coûte sans rendre l''image plus nette.' @(@('Auto / Default','default'),@('1080p  •  1920×1080','1920x1080'),@('1440p  •  2560×1440','2560x1440'),@('UW 1440p  •  3440×1440','3440x1440'),@('4K  •  3840×2160','3840x2160'))))
    $upscalerOptions = New-Object 'System.Collections.Generic.List[object]'
    if ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasDlss) { [void]$upscalerOptions.Add(@('DLSS','dlss')) }
    if ($script:HardwareProfile.HasFsr) { [void]$upscalerOptions.Add(@('FSR','fsr')) }
    [void]$upscalerOptions.Add(@('Upscaler du jeu (TAAU)','off'))
    [void]$upscalerOptions.Add(@('Défaut du fichier','default'))
    [void]$l.Children.Add((ComboRow 'upscaler' 'Upscaler' ('Conseillé ici : ' + [string]$script:HardwareProfile.PreferredUpscaler + '. Le DLSS donne une image plus stable et plus nette que l''upscaler du jeu à coût égal.') $upscalerOptions.ToArray()))
    $upscalerModeOptions = New-Object 'System.Collections.Generic.List[object]'
    if ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasDlss) { [void]$upscalerModeOptions.Add(@('Native / DLAA (×1.00)','native')) }
    foreach($pair in @(@('Ultra Quality (×0.77)','ultra quality'),@('Quality (×0.67)','quality'),@('Balanced (×0.58)','balanced'),@('Performance (×0.50)','performance'),@('Ultra Performance (×0.33)','ultra performance'),@('Défaut','default'))) { [void]$upscalerModeOptions.Add($pair) }
    [void]$l.Children.Add((ComboRow 'upscaler_mode' 'Mode DLSS / FSR' 'Facteur de rendu interne par côté (valeurs du moteur Nebula Engine). Quality = le meilleur compromis netteté / FPS sur 8 Go en 1440p. À choisir ici, avant de jouer : changé en pleine partie avec F10, il garde environ 700 Mo de mémoire vidéo occupés jusqu''au redémarrage du jeu (mesuré sur RTX 4060).' $upscalerModeOptions.ToArray()))
    $dlssModels=@(@('Auto / moteur','default'),@('M — transformer récent','M'),@('L — transformer, ultra perf.','L'),@('K — transformer, plus léger','K'),@('J','J'))
    if (-not (Test-EngineFeature 'LARP_PRESENT_GATE')) { $dlssModels += @(@('E — CNN','E'),@('D — CNN','D'),@('C — CNN','C'),@('B — CNN','B'),@('A — CNN','A')) }
    [void]$l.Children.Add((ComboRow 'dlssPreset' 'DLSS — modèle' 'Modèles du SDK DLSS 310.x installé. M et L (transformer 2e génération) sont les plus nets; RTX 40/50 les exécutent en FP8. K est plus léger sur RTX 20/30.' $dlssModels))
    if (-not $script:HardwareProfile.IsNvidiaRtx) { $script:Controls['dlssPreset'].IsEnabled = $false }
    [void]$l.Children.Add((ComboRow 'upscaler_sharpening' 'Netteté après upscaling' 'AMD RCAS/CAS sous DLSS, RCAS sous FSR. 0.3 retire le léger voile du DLSS sans halos.' @(@('Défaut','default'),@('Off','off'),@('0.1','0.1'),@('0.2','0.2'),@('0.3','0.3'),@('0.4','0.4'),@('0.5','0.5'),@('0.6','0.6'),@('0.8','0.8'),@('1.0','1'))))
    [void]$l.Children.Add((ComboRow 'upscaler_sharpener' 'Filtre de netteté DLSS' 'RCAS : anti-halo et débruitage (conseillé). CAS : micro-contraste plus marqué. NIS : filtre de NVIDIA.' @(@('Défaut (RCAS)','default'),@('RCAS','rcas'),@('CAS','cas'),@('NIS (NVIDIA)','nis'))))
    [void]$l.Children.Add((ComboRow 'mipBias' 'Netteté des textures sous DLSS / FSR' 'LARP_MIP_BIAS de Nebula Engine. Auto applique la formule NVIDIA log2(rendu/sortie) − 1 : les textures restent aussi fines qu''en natif malgré le rendu interne réduit. Auto doux : log2(rendu/sortie). Sans upscaler, aucun effet. Peut ajouter un léger scintillement sur les grilles fines.' @(@('Défaut Nebula Engine','default'),@('Auto — formule NVIDIA (plus net)','auto'),@('Auto doux','auto-soft'),@('Désactivé (0)','0'))))
    $afHint = 'Rend nets les sols, routes et murs vus de biais (au loin) : le moteur passe à 16× les filtres de textures répétées du jeu. Les ombres, filtres « pixel » et shaders de remplacement gardent les leurs. Coût en FPS très faible sur les cartes récentes. À la première partie en 16×, les pipelines concernés sont recompilés une fois (quelques saccades), puis gardés en cache. Repris d''une proposition open source (#4136) non encore intégrée au moteur d''origine.'
    if (-not (Test-EngineFeature 'LARP_ANISOTROPY')) { $afHint = 'Le moteur utilisé ne lit pas encore ce réglage (il faut le moteur Nebula avec filtrage 16×) : enregistré mais sans effet pour l''instant. ' + $afHint }
    if (-not (Test-EngineFeature 'anisotropic_filtering')) { [void]$l.Children.Add((ComboRow 'anisotropy' 'Filtrage des textures' $afHint @(@('16× anisotrope (par défaut)','auto'),@('Filtres d''origine du jeu','off')))) }
    $rrHint = if (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss\nvngx_dlssd.dll')) { 'DLSS Ray Reconstruction remplace les débruiteurs du jeu pour les reflets et ombres RT : plus de détails, coût GPU en plus. Utile seulement avec le ray tracing matériel.' } else { 'nvngx_dlssd.dll absent du dossier dlss : Ray Reconstruction indisponible.' }
    [void]$l.Children.Add((ComboRow 'ray_reconstruction' 'Ray Reconstruction (DLSS-RR)' $rrHint @(@('Défaut','default'),@('Activé','on'),@('Désactivé','off'))))
    if (-not ($script:HardwareProfile.IsNvidiaRtx -and (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss\nvngx_dlssd.dll')))) { $script:Controls['ray_reconstruction'].IsEnabled = $false }
    $nr = Get-NeuralRenderingState
    $nrReady = $nr.Ready
    $nrHint = $nr.Hint
    [void]$l.Children.Add((ComboRow 'neural_rendering' 'DLSS 5 Neural Rendering' $nrHint @(@('Défaut (désactivé)','default'),@('Activé','on'),@('Désactivé','off'))))
    [void]$l.Children.Add((ComboRow 'neural_rendering_scale' 'Résolution du rendu neuronal' 'Taille du modèle : plus grand = effet DLSS 5 plus visible (éclairage, matières, peau), plus de travail GPU et de VRAM. La sortie reste à la même taille. Voir le panneau DLSS 5 plus bas.' @(@('Défaut (100 %)','default'),@('100 %','100%'),@('75 %','75%'),@('50 %','50%'),@('25 %  •  8 Go et moins','25%'))))
    $nrPackage = if ($script:HardwareProfile.IsRtx50) { 'dlss-nr' } else { 'dlss-nr-compat' }
    if (-not $nrReady -and $script:HardwareProfile.IsNvidiaRtx -and $nrHint -like '*bouton ci-dessous*') {
        $nrButton = Button 'INSTALLER DLSS 5 (NEURAL RENDERING)' ([scriptblock]::Create("Install-VodkaRuntime '$nrPackage'")) $true
        $nrButton.Margin=[System.Windows.Thickness]::new(0,4,0,10); $nrButton.HorizontalAlignment='Left'; [void]$l.Children.Add($nrButton)
    }
    $fw = Get-FrameWarpState
    [void]$l.Children.Add((ComboRow 'frame_warp' 'Reflex 2 Frame Warp' $fw.Hint @(@('Défaut (désactivé)','default'),@('Activé','on'),@('Désactivé','off'))))
    [void]$l.Children.Add((ComboRow 'frame_warp_reach' 'Portée du Frame Warp' 'Degrés que Frame Warp peut tourner une image. 1,9° = le noyau le plus propre de NVIDIA; au-dessus, plus de traînées sur les bords.' @(@('Défaut (1,9°)','default'),@('1,0°','1.0'),@('1,5°','1.5'),@('1,9°','1.9'),@('2,5°','2.5'),@('3,0°','3.0'),@('4,0°','4.0'))))
    if (-not $fw.Ready) { $script:Controls['frame_warp'].IsEnabled = $false; $script:Controls['frame_warp_reach'].IsEnabled = $false }
    if (-not $nrReady) { $script:Controls['neural_rendering'].IsEnabled = $false; $script:Controls['neural_rendering_scale'].IsEnabled = $false }
    [void]$l.Children.Add((ComboRow 'rt' 'Ray tracing' 'Matériel : ombres et éclairage RT du jeu (défaut Nebula Engine). Désactivé (LARP_RT=off) : DÉCONSEILLÉ. Nebula Engine prévient que le jeu compte sur son ray tracing pour l''éclairage : coupé, les intérieurs deviennent noirs avec des points blancs et le bloom brûle tout. Pris en compte au lancement.' @(@('Matériel','hardware'),@('Désactivé','off'))))
    [void]$l.Children.Add((ComboRow 'texture_detail' 'Textures' 'Chaque niveau en moins retire environ les trois quarts de la mémoire des textures proches (doc Nebula Engine). Sur 8 Go en 1440p : 1 niveau en moins évite les textures tardives.' @(@('Défaut','default'),@('Complètes','full'),@('1 niveau en moins','1 level down'),@('2 niveaux en moins','2 levels down'))))
    [void]$screen.Children.Add((ComboRow 'display_mode' 'Fenêtre' 'Sans bordure : Direct Flip et Alt+Tab instantané. Alt+Entrée bascule en jeu.' @(@('Défaut','default'),@('Sans bordure','borderless'),@('Fenêtré','windowed'))))
    [void]$screen.Children.Add((ComboRow 'hdr' 'Sortie HDR10' 'Uniquement avec un écran HDR et le HDR Windows activé.' @(@('Défaut','default'),@('Activé','on'),@('Désactivé','off'))))
    $hdrPeak = @(,@('Défaut (1000 nits)','default')) + @($script:VodkaPictureKeys['hdr_peak_brightness'] | ForEach-Object { ,@(($_ + ' nits'),$_) })
    [void]$screen.Children.Add((ComboRow 'hdr_peak_brightness' 'HDR : luminosité de crête' 'Mets la luminosité maximale de ton écran (fiche technique, souvent 400 à 1000 nits). Seulement avec HDR10 activé; réglable aussi en direct dans F10 > HDR & FX.' $hdrPeak))
    $hdrSteps = @(,@('Défaut (50)','default')) + @($script:VodkaPictureKeys['hdr_brightness'] | ForEach-Object { ,@($_,$_) })
    [void]$screen.Children.Add((ComboRow 'hdr_brightness' 'HDR : luminosité générale' 'Luminosité de toute l''image sous la crête. 50 = valeur du jeu.' $hdrSteps))
    [void]$screen.Children.Add((ComboRow 'hdr_black_level' 'HDR : niveau des noirs' 'Plus bas = noirs plus profonds. 50 = valeur du jeu.' $hdrSteps))
    $hdrHud = @(,@('Défaut (150 nits)','default')) + @($script:VodkaPictureKeys['hdr_paper_white'] | ForEach-Object { ,@(($_ + ' nits'),$_) })
    [void]$screen.Children.Add((ComboRow 'hdr_paper_white' 'HDR : luminosité du HUD' 'Luminosité de l''interface, des menus et des HUD F9/F10.' $hdrHud))
    $fovOptions = New-Object 'System.Collections.Generic.List[object]'
    [void]$fovOptions.Add(@('Défaut du jeu','default'))
    foreach ($deg in @(70,75,80,85,90,95,100,105,110,115,120)) { [void]$fovOptions.Add(@(([string]$deg + '°'),[string]$deg)) }
    [void]$screen.Children.Add((ComboRow 'first_person_fov' 'Champ de vision 1re personne' 'Option de Nebula Engine Beta (build 1.0.2.1). Degrés horizontaux en 16:9; le zoom reste actif. Réglable aussi en jeu avec F10; F7 bascule la vue 1re personne.' $fovOptions.ToArray()))
    $left.Child=$l; [System.Windows.Controls.Grid]::SetColumn($left,0); [void]$grid.Children.Add($left)

    $right=Panel 20; $r=New-Object System.Windows.Controls.StackPanel
    [void]$r.Children.Add((Section 'FLUIDITÉ / MONDE' 'Frame Generation, Reflex, plafond et densités.'))
    $frameGeneratorOptions = New-Object 'System.Collections.Generic.List[object]'
    if ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasStreamline) { [void]$frameGeneratorOptions.Add(@('DLSS','dlss')) }
    if ($script:HardwareProfile.HasFsr) { [void]$frameGeneratorOptions.Add(@('FSR','fsr')) }
    if ($script:HardwareProfile.HasXeSsfG -and ($script:HardwareProfile.IsNvidiaRtx -or $script:HardwareProfile.IsRadeonRdna2Plus)) { [void]$frameGeneratorOptions.Add(@('XeSS','xess')) }
    if ($frameGeneratorOptions.Count -eq 0) { [void]$frameGeneratorOptions.Add(@('FSR — runtime à installer','fsr')) }
    [void]$r.Children.Add((ComboRow 'frame_generator' 'Générateur d''images' 'DLSS (Streamline) sur RTX 40/50, ou RTX 20/30 via MFG-Unlocker; FSR et XeSS 2× sur toute carte compatible.' $frameGeneratorOptions.ToArray()))
    $frameOptions = New-Object 'System.Collections.Generic.List[object]'
    [void]$frameOptions.Add(@('Désactivé','off'))
    if ($script:HardwareProfile.MaxFrameGeneration -ne 'off') { [void]$frameOptions.Add(@('2×','2x')) }
    if ($script:HardwareProfile.MaxFrameGeneration -eq '4x') {
        $mfgLabel = if ($script:HardwareProfile.NativeMfg) { '' } else { ' — MFG-Unlocker, non officiel NVIDIA' }
        [void]$frameOptions.Add(@(('3×' + $mfgLabel),'3x')); [void]$frameOptions.Add(@(('4×' + $mfgLabel),'4x'))
    }
    $frameHint = 'Nebula Engine accepte 2× à 4×. Les images générées doublent ou triplent le compteur, pas la réactivité : vise au moins 50-60 FPS natifs avant de l''activer.'
    if ($script:HardwareProfile.IsRtx40) { $frameHint = 'RTX 40 : 2× est le mode officiel NVIDIA. 3×/4× passent par MFG-Unlocker (tiers, non officiel) : plus d''artefacts possibles. ' + $frameHint }
    [void]$r.Children.Add((ComboRow 'frame_generation' 'Frame Generation' $frameHint $frameOptions.ToArray()))
    # The MFG-Unlocker multiplier and switch live in the MFG-Unlocker panel (New-MfgPanel).
    [void]$r.Children.Add((ComboRow 'reflex' 'NVIDIA Reflex' 'Réduit la latence. Boost garde aussi la carte à sa fréquence maximale.' @(@('Boost','boost'),@('Activé','on'),@('Désactivé','off'),@('Défaut','default'))))
    if (-not $script:HardwareProfile.IsNvidiaRtx) { $script:Controls['reflex'].IsEnabled = $false }
    [void]$r.Children.Add((ComboRow 'frame_rate' 'Plafond de FPS natifs' 'Le jeu accepte 20, 30, 40, 60 ou 120 FPS natifs; 120 ne sert que si ta carte dépasse vraiment 60. « Défaut » plafonne à 30 images calculées. Avec Frame Generation 2×, 60 natifs donnent jusqu''à 120 images affichées sur ton écran 144 Hz.' @(@('Défaut','default'),@('30 FPS','30'),@('40 FPS','40'),@('60 FPS','60'),@('120 FPS','120'))))
    [void]$r.Children.Add((ComboRow 'draw_scale' 'Distance de dessin' 'Nebula Engine va de 20 % à 150 %. Au-dessus de 100 % : plus de détails au loin, plus de charge CPU/GPU. En dessous : moins d''appels de rendu (réglable aussi avec F10).' @(@('150%','1.5'),@('125%','1.25'),@('100%','1.0'),@('90%','0.9'),@('80%','0.8'),@('70%','0.7'),@('60%','0.6'),@('50%','0.5'))))
    [void]$r.Children.Add((ComboRow 'crowd_density' 'Densité de foule' 'De 0 % à 150 % dans Nebula Engine. Moins de PNJ = moins de charge CPU (IA et rendu); plus = ville plus vivante.' @(@('150%','1.5'),@('125%','1.25'),@('100%','1.0'),@('85%','0.85'),@('75%','0.75'),@('65%','0.65'),@('50%','0.5'),@('25%','0.25'))))
    [void]$r.Children.Add((ComboRow 'traffic_density' 'Densité du trafic' 'De 0 % à 150 %. Moins de véhicules simulés = trajets plus fluides en ville.' @(@('150%','1.5'),@('125%','1.25'),@('100%','1.0'),@('85%','0.85'),@('75%','0.75'),@('65%','0.65'),@('50%','0.5'),@('25%','0.25'))))
    $reserveHint = 'Nebula Engine --card-budget : le moteur se règle sur un budget VRAM plus bas pour laisser de la place au navigateur, à Discord ou à OBS. N''agit que si la valeur est inférieure au budget que Windows donne déjà au jeu. Textures un peu plus basses possibles, moins de risque de saccades quand la carte est pleine.'
    if ([int]$script:HardwareProfile.VramGb -gt 0) { $reserveHint = ('Carte de ' + [int]$script:HardwareProfile.VramGb + ' Go. ') + $reserveHint }
    [void]$r.Children.Add((ComboRow 'vramReserveMb' 'Réserve VRAM pour les autres programmes' $reserveHint @(@('Aucune (défaut Nebula Engine)','0'),@('1 Go','1024'),@('1,5 Go','1536'),@('2 Go','2048'))))
    if ([int]$script:HardwareProfile.VramGb -le 0) { $script:Controls['vramReserveMb'].IsEnabled = $false }
    [void]$r.Children.Add((ComboRow 'gamePriority' 'Priorité du jeu (Nebula)' 'Option propre à Nebula : règle la priorité Windows du processus Nebula Engine juste après le lancement. N''affecte que cette session de jeu; aucun réglage système n''est modifié.' @(@('Normale','normal'),@('Supérieure à la normale','abovenormal'),@('Haute','high'))))
    [void]$r.Children.Add($screen); $right.Child=$r; [System.Windows.Controls.Grid]::SetColumn($right,1); [void]$grid.Children.Add($right)
    [void]$script:Stack.Children.Add($grid)
    [void]$script:Stack.Children.Add((New-MfgPanel))
    [void]$script:Stack.Children.Add((New-Dlss5Panel))

    # Options of engine 0.9.1 that Nebula did not show; a row appears only if the chosen engine has the setting.
    $more=Panel 20; $mo=New-Object System.Windows.Controls.StackPanel
    [void]$mo.Children.Add((Section 'MOTEUR : IMAGE ET DLSS 5' 'Réglages du moteur, aussi dans F10. « En direct » : change pendant la partie. « Au lancement » : pris en compte au prochain démarrage du jeu.'))
    $moreGrid=New-Object System.Windows.Controls.Primitives.UniformGrid; $moreGrid.Columns=2
    $onOff=@(@('Défaut','default'),@('Activé','on'),@('Désactivé','off'))
    $pct=@(@('Défaut','default'),@('Auto','auto'),@('100 %','100%'),@('80 %','80%'),@('75 %','75%'),@('60 %','60%'),@('50 %','50%'),@('40 %','40%'),@('25 %','25%'),@('20 %','20%'),@('0 %','0%'))
    foreach($entry in @(
        @('texture_sharpness','Netteté des textures','Au lancement. Nette : toute la finesse voulue par le jeu avec DLSS. Douce : si des grilles ou tissus scintillent.',@(@('Défaut (nette)','default'),@('Nette','sharp'),@('Douce','soft'),@('Désactivée (floue)','off'))),
        @('anisotropic_filtering','Filtrage 16x des sols','Au lancement. Routes, sols et murs nets vus de biais.',@(@('Défaut (activé)','default'),@('Activé','on'),@('Désactivé','off'))),
        @('full_reflections','Reflets en pleine finesse','Au lancement. Reflets plus nets dans l''eau et le verre, coûte quelques FPS.',$onOff),
        @('raw_reflections','Reflets bruts DLSS','Au lancement, avec Ray Reconstruction. Reflets plus riches, surtout sur l''eau la nuit; environ 200 Mo de mémoire vidéo en plus.',$onOff),
        @('color_filter','Filtre du voile jaune','En direct. Réduit la teinte jaune de l''image : 0 % n''y touche pas, 100 % corrige le plus.',@(@('Défaut','default'),@('0 %','0%'),@('25 %','25%'),@('50 %','50%'),@('75 %','75%'),@('100 %','100%'))),
        @('neural_rendering_preset','DLSS 5 : modèle','A : le principal. B : plus léger et plus rapide, choisi par Nebula sur 8 Go.',@(@('Auto','auto'),@('A — principal','A'),@('B — plus léger','B'))),
        @('neural_rendering_passes','DLSS 5 : passes','Une carte de 8 Go reste à 1 passe, même si tu en choisis plus.',@(@('Défaut','default'),@('1','1x'),@('2','2x'),@('3','3x'))),
        @('neural_rendering_style','DLSS 5 : style','Naturel garde les couleurs du jeu. Standard et Cinéma ajoutent du contraste.',@(@('Défaut','default'),@('Naturel','natural'),@('Standard','standard'),@('Cinéma','cinematic'))),
        @('neural_rendering_strength','DLSS 5 : force','En direct. Mélange avec l''image du jeu : plus haut = effet plus visible.',$pct),
        @('neural_rendering_detail','DLSS 5 : détails','En direct. Finesse ajoutée aux matières.',$pct),
        @('neural_rendering_local_tone','DLSS 5 : éclairage','En direct. Force du nouvel éclairage : c''est ce qui se voit le plus.',$pct),
        @('neural_rendering_skin_detail','DLSS 5 : peau','En direct. Détail de la peau des personnages.',$pct),
        @('neural_rendering_auto_mask','DLSS 5 : masque auto','En direct. Traite à part les personnages et le premier plan.',$onOff)
    )) {
        if (-not (Test-EngineFeature $entry[0])) { continue }
        $allowed=@($script:VodkaPictureKeys[$entry[0]]); if ($allowed.Count -eq 0) { continue }
        $options=@($entry[3] | Where-Object { $_[1] -eq 'default' -or $_[1] -in $allowed })
        $has=[string]$script:Ini[$entry[0]]
        if ($has -and $has -in $allowed -and @($options | Where-Object { $_[1] -eq $has }).Count -eq 0) { $options += ,@($has,$has) }
        if (@($options | Where-Object { $_[1] -eq 'default' }).Count -eq 0 -and -not $has) { $options = @(,@('Défaut','default')) + $options }
        [void]$moreGrid.Children.Add((ComboRow $entry[0] $entry[1] $entry[2] $options))
    }
    if (-not $nrReady) { foreach($key in @('neural_rendering_preset','neural_rendering_passes','neural_rendering_style','neural_rendering_strength','neural_rendering_detail','neural_rendering_local_tone','neural_rendering_skin_detail','neural_rendering_auto_mask')) { if($script:Controls.ContainsKey($key)){ $script:Controls[$key].IsEnabled=$false } } }
    if ($moreGrid.Children.Count -gt 0) { [void]$mo.Children.Add($moreGrid); $more.Child=$mo; [void]$script:Stack.Children.Add($more) }

    if (Test-EngineFeature 'controller_speaker_volume') {
        $padPanel=Panel 20; $pa=New-Object System.Windows.Controls.StackPanel
        [void]$pa.Children.Add((Section 'MANETTE DUALSENSE' 'Moteur 0.9.2 : gâchettes, vibrations, haut-parleur et barre lumineuse, en USB comme en Bluetooth. Aussi dans F10, page Controller, avec le changement des boutons.'))
        $padGrid=New-Object System.Windows.Controls.Primitives.UniformGrid; $padGrid.Columns=2
        $yes=@(@('Défaut','default'),@('Activé','on'),@('Désactivé','off'))
        $force=@(@('Défaut','default'),@('Désactivée','off')) + @(@('3','5','8') | ForEach-Object { ,@($_,$_) }) + @(,@('10 — comme sur PS5','10')) + @(@('12','15','20') | ForEach-Object { ,@($_,$_) })
        $ten=@(,@('Défaut','default')) + @(1..10 | ForEach-Object { ,@([string]$_,[string]$_) })
        $colors=@(@('Défaut','default'),@('Bleu','blue'),@('Rouge','red'),@('Ambre','amber'),@('Magenta','magenta'),@('Vert','green'),@('Violet','purple'),@('Blanc','white'))
        foreach($entry in @(
            @('controller_connection','Connexion','Auto : le câble s''il est branché, sinon Bluetooth.',@(@('Défaut (auto)','default'),@('Auto','auto'),@('Bluetooth','bluetooth'),@('USB','usb'))),
            @('controller_vibration_strength','Force des vibrations','S''ajoute au réglage du jeu : coupé dans le jeu, c''est coupé ici.',(@(@('Défaut','default'),@('Désactivées','off')) + @(1..10 | ForEach-Object { ,@([string]$_,[string]$_) }))),
            @('controller_haptics_boost','Vibrations renforcées','Plus fortes que sur PS5; au maximum, proche d''une manette Xbox.',@(@('Défaut','default'),@('Désactivé','off'),@('Faible','low'),@('Moyen','medium'),@('Fort','high'),@('Maximum','max'))),
            @('controller_trigger_strength','Force des gâchettes','10 = comme sur PS5. Au-dessus : plus dur, et la batterie part plus vite.',$force),
            @('controller_trigger_aim','Gâchette de visée (L2)','À pied. Défaut : suit la force des gâchettes.',$force),
            @('controller_trigger_shoot','Gâchette de tir (R2)','À pied. Défaut : suit la force des gâchettes.',$force),
            @('controller_trigger_brake','Frein (L2)','Au volant. Défaut : suit la force des gâchettes.',$force),
            @('controller_trigger_gas','Accélérateur (R2)','Au volant. Défaut : suit la force des gâchettes.',$force),
            @('controller_speaker','Haut-parleur de la manette','Téléphone, GPS et radio de la police. Coupé si un casque est branché sur la manette.',@(@('Défaut','default'),@('Manette seule','on'),@('Manette et enceintes','both'),@('Désactivé','off'))),
            @('controller_speaker_volume','Volume du haut-parleur','De 1 à 10.',$ten),
            @('controller_speaker_phone','Téléphone et GPS dans la manette','Il faut le haut-parleur activé.',$yes),
            @('controller_cop_scanner','Radio de la police dans la manette','Il faut le haut-parleur activé.',$yes),
            @('controller_light_bar','Gyrophares sur la barre lumineuse','Rouge et bleu quand la police te poursuit.',$yes),
            @('controller_light_bar_color','Couleur de la barre','Hors poursuite.',$colors),
            @('controller_light_bar_jason','Couleur avec Jason','Remplace la couleur de la barre avec Jason.',$colors),
            @('controller_light_bar_lucia','Couleur avec Lucia','Remplace la couleur de la barre avec Lucia.',$colors),
            @('controller_wanted_stars','Étoiles sur les voyants','Les petits voyants montrent ton niveau de recherche.',$yes),
            @('controller_touchpad','Pavé tactile','Un doigt déplace la carte, deux doigts zooment. Hors carte, glisser = flèches.',@(@('Défaut','default'),@('Carte','map'),@('Glissements','swipes'),@('Carte et glissements','map and swipes'),@('Désactivé','off'))),
            @('controller_touchpad_sensitivity','Sensibilité du pavé','De 1 à 10.',$ten),
            @('controller_touchpad_invert','Inverser le pavé sur la carte','Activé : ton doigt tire la carte.',$yes)
        )) {
            $options=@($entry[3]); $has=[string]$script:Ini[$entry[0]]
            if ($has -and $has -in @($script:VodkaPictureKeys[$entry[0]]) -and @($options | Where-Object { $_[1] -eq $has }).Count -eq 0) { $options += ,@($has,$has) }
            [void]$padGrid.Children.Add((ComboRow $entry[0] $entry[1] $entry[2] $options))
        }
        [void]$pa.Children.Add($padGrid); $padPanel.Child=$pa; [void]$script:Stack.Children.Add($padPanel)
    }

    $fx=Panel 20; $f=New-Object System.Windows.Controls.StackPanel
    [void]$f.Children.Add((Section 'FLOUS ET EFFETS D''ÉCRAN' 'Tous désactivables. « Image nette » les coupe d''un coup.'))
    $fxGrid=New-Object System.Windows.Controls.Primitives.UniformGrid; $fxGrid.Columns=2
    foreach($entry in @(@('motion_blur','Flou de mouvement','Flou du jeu lors des mouvements rapides.'),@('depth_of_field','Profondeur de champ','Flou d''arrière-plan (expérimental dans Nebula Engine, au prochain lancement).'),@('heat_haze','Mirage de chaleur','Ondulation de chaleur; le ciel reste intact.'),@('vignette','Vignette','Coins assombris.'),@('aim_vignette','Vignette visée / vitesse','Assombrissement en visée et à grande vitesse (build 1.0.2.1).'),@('dark_edges','Bords sombres','Option partielle : si des blocs carrés apparaissent, réactive-la.'))) {
        [void]$fxGrid.Children.Add((ComboRow $entry[0] $entry[1] $entry[2] @(@('Défaut','default'),@('Désactivé','off'),@('Activé','on'))))
    }
    [void]$f.Children.Add($fxGrid)
    $fx.Child=$f; [void]$script:Stack.Children.Add($fx)

    $adv=Panel 20; $av=New-Object System.Windows.Controls.StackPanel
    [void]$av.Children.Add((Section 'RÉGLAGES INTERNES DU JEU (AVANCÉ)' 'Champs graphiques du jeu que Nebula Engine écrit mais classe « non testés » : leur effet exact sur PC n''est pas vérifié. Défaut = valeur du jeu. Le launcher officiel ne les montre pas.'))
    $advGrid=New-Object System.Windows.Controls.Primitives.UniformGrid; $advGrid.Columns=2
    $q=@(@('Défaut','default'),@('Faible','low'),@('Moyen','medium'),@('Élevé','high'),@('Ultra','ultra'))
    foreach($entry in @(@('reflection_quality','Reflets','Qualité des reflets (appliquée au démarrage : un crash a été signalé en la changeant en jeu).'),@('directional_shadow_quality','Ombres du soleil','Qualité des ombres directionnelles.'),@('local_shadow_quality','Ombres des lumières','Ombres des lampes et phares.'),@('volumetrics_quality','Volumétrie','Brouillard et rayons de lumière.'),@('water_quality','Eau','Qualité de l''eau.'),@('particle_quality','Particules','Fumée, étincelles, débris.'),@('global_illumination_quality','Illumination globale','Lumière indirecte. Nebula Engine Beta/0.7.1 a corrigé les reflets rayés et l''eau en Ultra.'),@('lighting_quality','Éclairage','Qualité de l''éclairage du jeu.'))) {
        [void]$advGrid.Children.Add((ComboRow $entry[0] $entry[1] $entry[2] $q))
    }
    $dist=@(@('Défaut','default'),@('×0.5','0.5'),@('×0.75','0.75'),@('×1','1'),@('×1.5','1.5'),@('×2','2'))
    [void]$advGrid.Children.Add((ComboRow 'lod_scale' 'Distance des détails d''objets' 'Plus haut = moins de changements de détail visibles au loin, plus de charge CPU/GPU.' $dist))
    [void]$advGrid.Children.Add((ComboRow 'grass_lod' 'Distance de l''herbe' 'Distance d''affichage du détail de l''herbe.' $dist))
    [void]$av.Children.Add($advGrid)
    $expander=New-Object System.Windows.Controls.Expander; $expander.Margin=[System.Windows.Thickness]::new(0,12,0,0); $expander.Foreground=Brush '#62D8C8'
    $expander.Header=(Txt ('TOUS LES CHAMPS DU JEU EXPOSÉS PAR ' + $script:EngineName + ' ' + $script:VodkaVersion + ' (' + $script:VodkaUntestedKeys.Count + ') — distances de textures, eau, ombres RT, arbres, cheveux, biais de texture…') 11 '#62D8C8' 'Bold')
    $expander.Add_Expanded({
        param($sender,$eventArgs)
        if ($null -ne $sender.Content) { return }
        $allGrid=New-Object System.Windows.Controls.Primitives.UniformGrid; $allGrid.Columns=2
        foreach ($key in $script:VodkaUntestedKeys.Keys) {
            if ($script:Controls.ContainsKey($key)) { continue }
            $info = $script:VodkaUntestedInfo[$key]
            $options = New-Object 'System.Collections.Generic.List[object]'; [void]$options.Add(@('Défaut','default'))
            foreach ($v in $script:VodkaUntestedKeys[$key]) { [void]$options.Add(@([string]$v,[string]$v)) }
            $hint = [string]$info[1] + $(if([string]$info[2] -eq 'Reset'){' (le moteur reconstruit ses ressources)'}else{''})
            [void]$allGrid.Children.Add((ComboRow $key ([string]$info[0]) $hint $options.ToArray()))
        }
        $sender.Content=$allGrid
    })
    [void]$av.Children.Add($expander)
    $adv.Child=$av; [void]$script:Stack.Children.Add($adv)

    $advanced=Panel 20; $a=New-Object System.Windows.Controls.StackPanel
    [void]$a.Children.Add((Section 'MOTEUR Nebula Engine' 'Options de lancement passées au moteur.'))
    [void]$a.Children.Add((ComboRow 'subrenderWorkers' 'Workers de rendu' ('Profil auto : ' + [string]$script:HardwareProfile.Workers + ' workers pour ' + [string]$script:HardwareProfile.CpuName + '.') @(@('Auto (Nebula Engine selon le processeur)','0'),@('5','5'),@('6','6'),@('7','7'),@('8','8'))))
    [void]$a.Children.Add((ComboRow 'shaderPrepMode' 'Préparation shaders / pipelines' 'Équilibré prépare les pipelines déjà utilisés; Complet en prépare davantage avant de jouer (moins de saccades de première visite); Rapide compile en jeu. Le cache n''est jamais vidé.' @(@('Équilibré — conseillé','balanced'),@('Complet — plus long','full'),@('Rapide — compilation en jeu','fast'))))
    $mfgHint = if($script:HardwareProfile.IsTarget3070Profile) { 'Activé en MFG 2× pour le profil RTX 3070 si XeMFG est vérifié; les autres RTX 30 le gardent désactivé par défaut.' } else { 'Option tierce (dashdogy/MFG-Unlocker) intégrée par Nebula Engine; nécessaire pour 3×/4× sur RTX 40.' }
    foreach($entry in @(@('asyncCompute','Calcul asynchrone','Utiliser les files de calcul GPU en parallèle.'),@('lazyPipelines','Pipelines différés','Accélère la préparation mais crée des saccades quand un nouveau pipeline arrive; désactivé conseillé.'),@('vsync','V-Sync','Synchroniser la présentation à lʼécran.'),@('allowTearing','Autoriser le tearing','Décoché : Nebula Engine reçoit LARP_NO_TEARING=1.'),@('fpsCounter','Petit compteur FPS Nebula','Un seul chiffre en haut à droite de l''écran : les images que tu vois, Frame Generation comprise (sans Frame Generation : les vraies). Calculé depuis le journal Nebula Engine (vraies images × images affichées par vraie image), mis à jour toutes les 5 secondes. Les clics passent au travers.'),@('perfOverlay','HUD Nebula Engine au lancement','F9 bascule son affichage en jeu (FPS, temps par image, VRAM).'),@('autoMinimize','Réduire Nebula après lancement','Nebula ne dessine plus rien pendant le jeu.'),@('ultrawide','Ultrawide / taille d''écran','VI-Ultrawide intégré à Nebula Engine : sortie à la taille réelle de l''écran.'),@('weatherFix','Correctif météo','Option de compatibilité Nebula Engine.'),@('skipIntro','Ignorer lʼintroduction','Passer la séquence de démarrage.'),@('parachuteGuard','Garde-fou mission parachute','LARP_PARACHUTE_GUARD (Nebula Engine Beta) : protection facultative contre un crash connu de la mission en parachute, build Series X 1.0.2.1.'),@('recordPriority','Priorité des threads de rendu (test)','LARP_RECORD_PRIORITY (Nebula Engine Beta, expérimental) : priorité plus haute pendant l''enregistrement du rendu, dans la limite du jeu. À mesurer avec F9.'),@('instanceListGuard','Garde anti-crash : liste d''instances (Nebula Engine Beta)','LARP_INSTANCE_LIST_GUARD=1 (coupé par défaut) : le jeu 1.0.2.1 remplit une liste de taille fixe sans vérifier sa capacité; au-delà de 47 500 entrées il écrase sa propre mémoire et plante (crash reproductible à la fin du chapitre 1, hôpital). Ce garde l''empêche. Rien n''est accroché sans cette case.'),@('gpuTimes','Mesurer ce qui coûte des FPS (diagnostic)','LARP_CARD_TIMES=1 (coupé par défaut) : le moteur note dans son journal le temps de carte graphique pris par chaque effet. Active-le pour une partie de 5 minutes, puis coupe-le : la mesure elle-même coûte un peu.'),@('reflectionStripeFix','Reflets sans rayures (Nebula Engine Beta)','LARP_P11_SPLIT=0 (coupé par défaut) : la découpe « phase 11 » de Nebula Engine peut laisser des rayures dans les reflets sur certaines cartes NVIDIA; la couper les enlève, pour un léger coût CPU. La découpe de l''éclairage (LARP_LIGHTING_SPLIT) est déjà coupée par défaut depuis 0.7.7.'),@('adaptiveMipLimits','Textures rattrapées plus vite (test)','LARP_ADAPTIVE_MIP_LIMITS (Nebula Engine, expérimental, coupé par défaut) : après deux images lentes, jusqu''à 4× plus de demandes de textures par image pour rattraper le flou; garde le budget de pages du jeu et revient à la normale sous pression RAM ou VRAM.'),@('dstoragePriorityMatch','Priorité du chargement disque (test)','LARP_DSTORAGE_PRIORITY=match (Nebula Engine, coupé par défaut) : les workers de stockage prennent la priorité des traducteurs de commandes, pour que la ville charge plus tôt quand ça saccade en « Chargement du monde ».'),@('textureAtCache','Cache de textures par worker (test)','LARP_TEXTURE_AT_CACHE (Nebula Engine Beta, expérimental) : chaque worker réutilise ses recherches de textures récentes. À mesurer avec F9.'),@('gpuCrashDiagnostics','Diagnostic de crash GPU','LARP_D3D12_DRED : détails supplémentaires dans les journaux si la carte plante. Un peu de coût CPU; à activer pour enquêter sur un crash.'),@('batchDetile','Décompression des textures par vagues (test)','décompression groupée (Nebula Engine Beta, optionnel) : regroupe le détuilage GPU des textures en streaming. À comparer avec F9 en roulant vite.'),@('rainFix','Correctif pluie (Nebula Engine Beta)','LARP_RAIN_FIX : rend la pluie qui manquait en balade libre (préréglages météo humides remplacés par des pluvieux). Missions et cinématiques gardent leur météo. F10 peut le changer en direct.'),@('heapDirect','Envoi GPU direct (test)','LARP_HEAP_DIRECT (Nebula Engine Beta, optionnel) : chemin d''envoi direct vers la carte. À comparer avec F9; à couper en cas de souci.'),@('scopedBarriers','Barrières GPU ciblées (test)','barrières GPU ciblées (Nebula Engine Beta, optionnel) : attentes GPU limitées aux ressources concernées. À comparer avec F9; à couper en cas de souci.'))) {
        $toggleKey=[string]$entry[0]
        $toggle=ToggleRow $toggleKey $entry[1] $entry[2] ([bool]$script:Config.launch.$toggleKey)
        $toggle.Add_Click({ Update-VramGuard })
        [void]$a.Children.Add($toggle)
    }
    $weatherHint = 'Variée (Nebula Engine Beta, venue de larp-more-better 0.8.1 et Beer 0.13.0) : plus de pluie, de brouillard, de nuages et d''orages en balade, par épisodes de 4 à 48 heures de jeu; 40 % du temps, le jeu garde sa propre météo. Les missions gardent la leur. Rien ne coûte en FPS. Remplace la météo corrigée pendant la partie.'
    if (-not (Test-EngineFeature 'LARP_WEATHER_VARIANCE')) { $weatherHint = 'Le moteur utilisé n''a pas encore la météo variée (il faut Nebula Engine Beta) : le choix est enregistré mais sans effet. ' + $weatherHint }
    [void]$a.Children.Add((ComboRow 'weatherMode' 'Météo' $weatherHint @(@('Corrigée (selon la case Correction météo, par défaut)','fix'),@('Variée (plus de pluie et d''orages)','varied'))))
    [void]$a.Children.Add((ComboRow 'perfOverlayMode' 'Mode du HUD F9 au lancement' 'Simple : FPS, images générées, temps par image, 1 % bas. Complet : graphe, GPU, CPU, RAM, détail VRAM, pipelines. F9 passe de l''un à l''autre en jeu.' @(@('Simple','mini'),@('Complet','medium'))))
    [void]$a.Children.Add((ComboRow 'dsInput' 'Manette PlayStation — lecture' 'Auto (défaut Nebula Engine) : HID natif, SDL en secours. Natif : lecture HID directe. SDL : si la manette ne répond plus en Auto (SDL3 à installer dans les runtimes Nebula Engine). Sans effet sur une manette Xbox.' @(@('Auto','auto'),@('Natif','native'),@('SDL','sdl'))))
    [void]$a.Children.Add((ComboRow 'perf_alerts' 'Alertes de performance (F11)' 'Auto : un bandeau seulement quand la mémoire vidéo, la mémoire du PC ou la compilation des shaders font vraiment baisser les FPS (F11 le cache). Toujours : montre en haut ce qui limite les FPS. Désactivé : rien. F9/F10 affichent aussi une ligne « Limiter: ».' @(@('Défaut (Auto)','default'),@('Auto','auto'),@('Toujours','always'),@('Désactivé','off'))))
    [void]$a.Children.Add((ComboRow 'panel_scale' 'Taille du HUD F9' 'Option de Nebula Engine Beta : agrandit ou réduit le HUD F9 et son texte.' @(@('Défaut (100 %)','default'),@('75 %','75%'),@('100 %','100%'),@('125 %','125%'),@('150 %','150%'),@('200 %','200%'))))
    $advanced.Child=$a; [void]$script:Stack.Children.Add($advanced)

    $keys=Panel 17; $k=New-Object System.Windows.Controls.StackPanel
    [void]$k.Children.Add((Txt 'TOUCHES EN JEU (VÉRIFIÉES DANS LE CODE)' 13 '#F0F5F9' 'SemiBold'))
    [void]$k.Children.Add((Txt ('F9 HUD Nebula Engine  •  F10 réglages Nebula Engine  •  F4 menu Zenix ' + $script:ZenixVersion + '  •  Insert panneau de performances Zenix  •  R1 + flèche gauche menu Zenix (manette)  •  Alt+Entrée fenêtre') 11 '#C1CEDA'))
    $keys.Child=$k; [void]$script:Stack.Children.Add($keys)
    $buttons=New-Object System.Windows.Controls.WrapPanel
    [void]$buttons.Children.Add((Button 'APPLIQUER AU PROCHAIN LANCEMENT' { if(Save-CurrentSettings) { Message 'Réglages enregistrés. La configuration précédente a été copiée dans config-backups.' 'Réglages' 'Information'; Set-Page 'graphics' } } $true))
    [void]$buttons.Children.Add((Button 'RESTAURER LES DÉFAUTS GRAPHIQUES' { Reset-GraphicsControls; Update-VramGuard }))
    [void]$buttons.Children.Add((Button 'APPLIQUER & LANCER LE JEU' { Start-GameDirect } $true))
    [void]$script:Stack.Children.Add($buttons)
    Update-VramGuard
}
function Save-Profile {
    $name=[Microsoft.VisualBasic.Interaction]::InputBox('Nom du profil graphique :','Enregistrer un profil','Mon profil')
    if([string]::IsNullOrWhiteSpace($name)){return}
    $profiles=@(); if(Test-Path $script:ProfilePath){try{$profiles=@(Get-Content $script:ProfilePath -Raw | ConvertFrom-Json)}catch{}}
    $profiles=@($profiles | Where-Object {$_.name -ne $name})
    $values=[ordered]@{}
    foreach($key in (@($script:LaunchComboKeys) + @($script:VodkaPictureKeys.Keys) + @($script:VodkaUntestedKeys.Keys))) {
        if($script:Controls.ContainsKey($key) -and $script:Controls[$key] -is [System.Windows.Controls.ComboBox]){ $values[$key]=Get-ComboValue $script:Controls[$key] }
    }
    foreach($key in $script:LaunchToggleKeys) { if($script:Controls.ContainsKey($key)){ $values[$key]=[bool]$script:Controls[$key].IsChecked } }
    $saved=[pscustomobject]@{name=$name.Trim();values=$values}
    $profiles+= $saved
    Save-Json $script:ProfilePath $profiles
    $profileCombo=$script:Controls['profile']
    if($null -ne $profileCombo) {
        $item=New-Object System.Windows.Controls.ComboBoxItem
        $item.Content=$saved.name; $item.Tag=$saved; $item=Style-ComboItem $item
        [void]$profileCombo.Items.Add($item); $profileCombo.SelectedItem=$item
    }
    Message "Profil « $name » enregistré dans Nebula." 'Profil enregistré' 'Information'
}

# A value changed in the game (F10) since Nebula read settings.ini wins over the old value still shown in Nebula, unless
# the player also changed that control in Nebula afterwards. Without this, Nebula wrote its old values over F10's.
function Sync-ExternalIniChanges {
    if (-not (Test-Path -LiteralPath $script:SettingsPath)) { return 0 }
    $fresh = Read-Ini $script:SettingsPath
    $taken = New-Object 'System.Collections.Generic.List[string]'
    foreach ($key in @($fresh.Keys)) {
        $new = [string]$fresh[$key]; $old = [string]$script:Ini[$key]
        if ($new -eq $old) { continue }
        if (-not $script:Controls.ContainsKey($key) -or $script:Controls[$key] -isnot [System.Windows.Controls.ComboBox]) { continue }
        $ui = Get-ComboValue $script:Controls[$key]
        if ($ui -eq $old -or ([string]::IsNullOrEmpty($old) -and $ui -eq 'default')) {
            Select-Combo $script:Controls[$key] $new
            if ((Get-ComboValue $script:Controls[$key]) -eq $new) { [void]$taken.Add("$key = $new") }
        }
    }
    $script:Ini = $fresh
    if ($taken.Count -gt 0) { Write-NebulaLog ('Réglages changés en jeu (F10) gardés : ' + ($taken -join ', ')) }
    return $taken.Count
}

function Save-CurrentSettings {
    if((Get-GameProcess).Count -gt 0){Message 'Le jeu tourne encore. Termine ta session avant dʼappliquer des paramètres.' 'Session en cours' 'Warning'; return $false}
    try { [void](Sync-ExternalIniChanges) } catch { Write-NebulaLog ('Relecture de settings.ini impossible : ' + $_.Exception.Message) }
    $guard = Get-VramGuard
    if ($guard.Level -eq 'ÉLEVÉ') {
        $why = if ($guard.Notes.Count -gt 0) { [Environment]::NewLine + '• ' + ($guard.Notes -join ([Environment]::NewLine + '• ')) } else { '' }
        $warning = $guard.Summary + $why + [Environment]::NewLine + [Environment]::NewLine + "Estimation Nebula (pas une mesure) : en ville, cette combinaison peut provoquer des saccades, des textures tardives ou une chute de FPS. Continuer quand même ?"
        $answer = [System.Windows.MessageBox]::Show($script:Window,$warning,'Garde-fou VRAM',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Warning)
        if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return $false }
    }
    $ini=@{}
    foreach($key in (@($script:VodkaPictureKeys.Keys) + @($script:VodkaUntestedKeys.Keys))){
        if($script:Controls.ContainsKey($key) -and $script:Controls[$key] -is [System.Windows.Controls.ComboBox]){
            $value = Get-ComboValue $script:Controls[$key]
            if ([string]::IsNullOrWhiteSpace($value)) { continue }
            # A control left on "default" keeps the file's own line untouched unless the file had a value.
            if ($value -eq 'default' -and -not $script:Ini.ContainsKey($key)) { continue }
            $ini[$key]=$value
        }
    }
    if($ini.frame_generator -ne 'dlss' -and $ini.frame_generation -in @('3x','4x')){$ini.frame_generation='2x'; Select-Combo $script:Controls.frame_generation '2x'}
    foreach ($key in @($ini.Keys)) {
        if (-not (Test-VodkaValue $key ([string]$ini[$key]))) { Message ("Valeur refusée par Nebula Engine : $key = " + $ini[$key] + ". Rien n'a été écrit.") 'Réglage invalide' 'Error'; return $false }
    }
    try {
        New-Item -ItemType Directory -Path $script:ConfigBackupPath -Force | Out-Null
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
        Copy-Item -LiteralPath $script:ConfigPath -Destination (Join-Path $script:ConfigBackupPath "launcher-config-$stamp.json")
        if(Test-Path $script:SettingsPath){Copy-Item -LiteralPath $script:SettingsPath -Destination (Join-Path $script:ConfigBackupPath "settings-$stamp.ini")}
        $prevMfgMultiplier=[string]$script:Config.launch.mfgMultiplier
        if($script:Controls.ContainsKey('mfgMultiplier')){ $script:Config.launch.mfgMultiplier=(Get-ComboValue $script:Controls.mfgMultiplier) }
        $lookBefore=[string]$script:Config.launch.nrLook
        if($script:Controls.ContainsKey('nrLook')){ $script:Config.launch.nrLook=(Get-ComboValue $script:Controls.nrLook) }
        # Written only with DLSS 5 on, and only when the look changes or the file has none: F10 changes are kept.
        if([string]$ini.neural_rendering -eq 'on' -and (Test-EngineFeature 'neural_rendering_style') -and ($lookBefore -ne [string]$script:Config.launch.nrLook -or -not $script:Ini.ContainsKey('neural_rendering_style'))){
            $lookLines=Get-Dlss5LookLines ([string]$script:Config.launch.nrLook)
            foreach($lookKey in $lookLines.Keys){ $ini[$lookKey]=$lookLines[$lookKey]; if($script:Controls.ContainsKey($lookKey)){ Select-Combo $script:Controls[$lookKey] $lookLines[$lookKey] } }
        }
        if($script:Controls.ContainsKey('anisotropy')){ $script:Config.launch.anisotropy=(Get-ComboValue $script:Controls.anisotropy) }
        $script:Config.launch.console=(Get-ComboValue $script:Controls.console)
        $script:Config.launch.resolution=(Get-ComboValue $script:Controls.resolution)
        $script:Config.launch.subrenderWorkers=[int](Get-ComboValue $script:Controls.subrenderWorkers)
        $script:Config.launch.dlssPreset=(Get-ComboValue $script:Controls.dlssPreset)
        $script:Config.launch.shaderPrepMode=(Get-ComboValue $script:Controls.shaderPrepMode)
        $script:Config.launch.perfOverlayMode=(Get-ComboValue $script:Controls.perfOverlayMode)
        if ((Get-ComboValue $script:Controls.rt) -eq 'off' -and [string]$script:Config.launch.rt -ne 'off') {
            $rtAnswer = [System.Windows.MessageBox]::Show($script:Window,('Ray tracing « Désactivé » : Nebula Engine prévient que le jeu compte sur son ray tracing matériel pour l''éclairage et les reflets. Coupé, l''éclairage des intérieurs se casse (zones noires avec des points blancs, portes et meubles qui brillent) et le bloom brûle l''image (CHANGELOG de Nebula Engine, 0.4.5).' + [Environment]::NewLine + [Environment]::NewLine + 'Oui : le couper quand même.' + [Environment]::NewLine + 'Non : garder le ray tracing matériel.'),'Ray tracing',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Warning)
            if ($rtAnswer -ne [System.Windows.MessageBoxResult]::Yes) { Select-Combo $script:Controls.rt 'hardware' }
        }
        $script:Config.launch.rt=(Get-ComboValue $script:Controls.rt)
        $script:Config.launch.gamePriority=(Get-ComboValue $script:Controls.gamePriority)
        $script:Config.launch.mipBias=(Get-ComboValue $script:Controls.mipBias)
        $script:Config.launch.vramReserveMb=[int](Get-ComboValue $script:Controls.vramReserveMb)
        if($script:Controls.ContainsKey('dsInput')){ $script:Config.launch.dsInput=(Get-ComboValue $script:Controls.dsInput) }
        foreach($key in $script:LaunchToggleKeys){ if($script:Controls.ContainsKey($key)){ $script:Config.launch.$key=[bool]$script:Controls[$key].IsChecked } }
        $script:Config.launch.perfOverlay=[bool]($script:Controls.perfOverlay.IsChecked -and $script:Config.launch.perfOverlayMode -ne 'off')
        Save-Json $script:ConfigPath $script:Config
        $mfgConfigPath=Join-Path $script:CoreRoot 'RTXMFG-Universal.json'
        if($script:Controls.ContainsKey('useMfgUnlocker') -and [bool]$script:Controls.useMfgUnlocker.IsChecked -and (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll')) -and $ini.frame_generator -eq 'dlss' -and $ini.frame_generation -match '^[2-4]x$') {
            # "Comme la Frame Generation" must track 2x/3x/4x changes made in game.
            # Fixed 5x/6x remain MFG-Unlocker's own modes, with the title requesting 2x.
            $followGame=[string]$script:Config.launch.mfgMultiplier -notin @('5','6')
            $desiredMultiplier=if($followGame){[int]$ini.frame_generation.Substring(0,1)}else{[int]$script:Config.launch.mfgMultiplier}
            $desiredMode=if($followGame){'follow'}else{'fixed'}
            if(-not $followGame) { $ini.frame_generation='2x'; if($script:Controls.ContainsKey('frame_generation')) { Select-Combo $script:Controls.frame_generation '2x' } }
            if(Set-MfgUnlockerChoice $mfgConfigPath $followGame $desiredMultiplier (Join-Path $script:ConfigBackupPath "mfg-settings-$stamp.json")) { Write-NebulaLog ('MFG-Unlocker : ' + $desiredMode + ' ' + $desiredMultiplier + 'x, un seul générateur (DLSS)') }
        }
        Write-PictureIni $ini; $script:Ini=Read-Ini $script:SettingsPath
        Write-NebulaLog ('Réglages appliqués (' + $ini.Count + ' valeurs). ' + $guard.Summary)
        return $true
    } catch { Message ("Échec de lʼapplication : " + $_.Exception.Message) 'Erreur de configuration' 'Error'; return $false }
}

# MFG-Unlocker reads this file beside the engine, never in the game's folder (Nebula wrote it there up to 1.26.0).
# Its other values are kept. With DLSS chosen, its XeSS generator is turned off: both were loaded on the card at once.
# MFG-Unlocker's own shortcuts work while playing. Found on 2026-12-23: Enter was « 4x » and Down « 2x », so each « OK » in a
# menu forced 4x (23 real frames per second instead of 27), and its panel opened on Backspace, Zenix's « back ».
# Shortcuts on keys the game uses are taken away before the launch; the panel moves to End. Others are kept.
$script:GameKeyCodes = @(0x08,0x09,0x0D,0x10,0x11,0x12,0x1B,0x20,0x25,0x26,0x27,0x28) + (0x41..0x5A)
function Get-SafeMfgShortcuts([string]$Text) {
    $out = New-Object 'System.Collections.Generic.List[string]'; $removed = New-Object 'System.Collections.Generic.List[string]'
    $section = ''; $toggle = $false
    foreach ($line in ($Text -replace "`r`n","`n").TrimEnd("`n").Split("`n")) {
        if ($line -match '^\s*\[(.+)\]\s*$') {
            if ($section -eq 'Overlay' -and -not $toggle) { $out.Add('ToggleKey=35'); $removed.Add('ToggleKey'); $toggle = $true }
            $section = $Matches[1]
        } elseif ($line -match '^\s*([^=\s]+)\s*=\s*(0x[0-9A-Fa-f]+|\d+)\s*$' -and ($section -eq 'Keybinds' -or $Matches[1] -eq 'ToggleKey')) {
            $name = $Matches[1]; $raw = $Matches[2]
            $code = $(if ($raw -like '0x*') { [Convert]::ToInt32($raw.Substring(2),16) } else { [int]$raw })
            $bad = $script:GameKeyCodes -contains $code
            if ($name -eq 'ToggleKey') { $toggle = $true; if ($bad) { $out.Add('ToggleKey=35'); $removed.Add($name); continue } }
            elseif ($bad) { $removed.Add($name); continue }
        }
        $out.Add($line)
    }
    if ($section -eq 'Overlay' -and -not $toggle) { $out.Add('ToggleKey=35'); $removed.Add('ToggleKey') }
    return [pscustomobject]@{ Text=(($out -join "`r`n") + "`r`n"); Removed=@($removed) }
}
function Repair-MfgShortcuts {
    $path = Join-Path $script:CoreRoot 'RTX40MFG-UI.ini'
    if (-not (Test-Path -LiteralPath $path)) { return }
    try {
        $safe = Get-SafeMfgShortcuts ([IO.File]::ReadAllText($path))
        if ($safe.Removed.Count -eq 0) { return }
        Copy-Item -LiteralPath $path -Destination ($path + '.avant-nebula') -Force
        [IO.File]::WriteAllText($path,$safe.Text,$script:Utf8NoBom)
        Write-NebulaLog ('MFG-Unlocker : raccourcis retirés des touches du jeu (' + ($safe.Removed -join ', ') + ') ; son panneau s''ouvre avec la touche Fin.')
    } catch { Write-NebulaLog ('Raccourcis MFG-Unlocker non vérifiés : ' + $_.Exception.Message) }
}

function Set-MfgUnlockerChoice([string]$Path,[bool]$FollowGame,[int]$Multiplier,[string]$Backup) {
    $mode=if($FollowGame){'follow'}else{'fixed'}
    $config=$null
    if(Test-Path -LiteralPath $Path){ try { $config=Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json } catch { $config=$null } }
    if($null -eq $config){ $config=[pscustomobject]@{} }
    $wanted=[ordered]@{ followGame=$FollowGame; mode=$mode; multiplier=$Multiplier }
    if($null -ne $config.PSObject.Properties['xemfgStandalone']){ $wanted.xemfgStandalone=0 }
    $changed=$false
    foreach($key in $wanted.Keys){
        $now=$config.PSObject.Properties[$key]
        if($null -eq $now -or [string]$now.Value -ne [string]$wanted[$key]){ $changed=$true; $config | Add-Member -NotePropertyName $key -NotePropertyValue $wanted[$key] -Force }
    }
    if(-not $changed){ return $false }
    if(Test-Path -LiteralPath $Path){ Copy-Item -LiteralPath $Path -Destination $Backup -Force }
    # The unlocker reads plain UTF-8 without a mark.
    [IO.File]::WriteAllText($Path,($config | ConvertTo-Json -Compress),(New-Object System.Text.UTF8Encoding($false)))
    return $true
}

# One line per event in logs\nebula.log. No user name, no personal path: the profile folder is replaced.
# What other programs hold in the card's memory. Windows' « GPU Process Memory » counters can report more than the
# card has (seen: Discord « 10 GB » on an 8 GB card using 0.9 GB in all), so 1.19.0's list was wrong. Since 1.21.0 the
# card's real total (nvidia-smi) decides first; a program's figure over that total is thrown away.
$script:VramClosable = @('Discord','DiscordPTB','DiscordCanary','NVIDIA Overlay','NVIDIA Share')
$script:VramBrowsers = @('chrome','msedge','firefox','opera','opera_gx','brave','vivaldi')
function Get-GpuMemoryUsers([int]$MinMb = 300) {
    $list = New-Object System.Collections.Generic.List[object]
    if ($env:NEBULA_VRAM_CHECK -eq '0') { return $list }
    try {
        $samples = (Get-Counter '\GPU Process Memory(*)\Dedicated Usage' -ErrorAction Stop).CounterSamples
    } catch { Write-NebulaLog ('Vérification VRAM impossible : ' + $_.Exception.Message); return $list }
    $byName = @{}
    foreach ($s in $samples) {
        if ($s.CookedValue -lt 1MB) { continue }
        $m = [regex]::Match([string]$s.InstanceName,'pid_(\d+)'); if (-not $m.Success) { continue }
        $id = [int]$m.Groups[1].Value; if ($id -eq $PID) { continue }
        $proc = Get-Process -Id $id -ErrorAction SilentlyContinue; if ($null -eq $proc) { continue }
        $name = [string]$proc.ProcessName
        if ($name -in @('dwm','vodka','vodka-launcher','System','Idle','csrss')) { continue }
        if (-not $byName.ContainsKey($name)) { $byName[$name] = [pscustomobject]@{ Name=$name; Mb=0; Ids=(New-Object System.Collections.Generic.List[int]) } }
        $byName[$name].Mb += [math]::Round($s.CookedValue / 1MB)
        if (-not $byName[$name].Ids.Contains($id)) { $byName[$name].Ids.Add($id) }
    }
    foreach ($e in ($byName.Values | Sort-Object Mb -Descending)) { if ($e.Mb -ge $MinMb) { $list.Add($e) } }
    return $list
}

# Before Play on a card of 8 GB or less: says which programs hold the card's memory and, only on « Oui »,
# closes Discord and the NVIDIA overlay (both start again on their own; browsers are only named, so no tab is lost).
# Returns $false when the player cancels the launch.
function Get-CardMemoryMb {
    $smi = Join-Path $env:WINDIR 'System32\nvidia-smi.exe'
    if (-not (Test-Path -LiteralPath $smi)) { return -1 }
    try {
        $line = [string](@(& $smi '--query-gpu=memory.used' '--format=csv,noheader,nounits')[0])
        $mb = 0; if ([int]::TryParse($line.Trim(),[ref]$mb)) { return $mb }
    } catch { Write-NebulaLog ('Mémoire de la carte illisible : ' + $_.Exception.Message) }
    return -1
}

# A program's counter can pass what the card holds in all just now (part of it already moved to RAM) and still be the
# heaviest one: until 1.34.4 Roblox Studio (1.9 GB shown, 1.6 GB used in all) was dropped from the list for that.
# Only a figure larger than the whole card is nonsense (Discord « 10 GB » on 8 GB): that one is thrown away.
function Select-CardUsers($Users,[int]$CardMb,[int]$TotalMb) {
    foreach ($u in @($Users)) {
        if ($null -eq $u -or $u.Mb -gt $TotalMb) { continue }
        if ($u.Mb -gt $CardMb) { $u.Mb = $CardMb }
        $u
    }
}

# Heavy programs Nebula never closes itself (unsaved work): they are named so the player can close them.
function Get-HeavyVramText($Users) {
    $heavy = @($Users | Where-Object { $_.Mb -ge 500 -and $_.Name -notin $script:VramClosable -and $_.Name -notin $script:VramBrowsers })
    if ($heavy.Count -eq 0) { return '' }
    $names = @($heavy | ForEach-Object { $(if ($_.Name -like 'RobloxStudio*') { 'Roblox Studio' } else { $_.Name }) + ' (' + [Math]::Round($_.Mb / 1024,1) + ' Go)' })
    return 'À fermer toi-même après avoir enregistré ton travail : ' + ($names -join ', ') + '. Ouvert pendant le jeu, il prend la mémoire des textures : flou et saccades.'
}

# Windows' memory is checked whatever the card holds: in 1.34.3 this warning was skipped when the card had room.
function Confirm-Commit([string]$Commit) {
    if (-not $Commit) { return $true }
    $nl = [Environment]::NewLine
    $go = [System.Windows.MessageBox]::Show($script:Window,$Commit + $nl + $nl + 'OK : lancer quand même.' + $nl + 'Annuler : revenir pour fermer un programme.','Mémoire de Windows',[System.Windows.MessageBoxButton]::OKCancel,[System.Windows.MessageBoxImage]::Warning)
    return ($go -eq [System.Windows.MessageBoxResult]::OK)
}

function Invoke-VramPreflight {
    $hw = $script:HardwareProfile
    $commit = Get-CommitIssue
    if ($commit) { Write-NebulaLog $commit }
    if ($null -eq $hw -or -not $hw.IsNvidiaRtx -or [int]$hw.VramGb -le 0 -or [int]$hw.VramGb -gt 8) { return (Confirm-Commit $commit) }
    if ($env:NEBULA_VRAM_CHECK -eq '0') { return (Confirm-Commit $commit) }
    # Windows and a normal desktop use about 1 GB: under 1.5 GB there is nothing worth closing.
    $cardMb = Get-CardMemoryMb
    if ($cardMb -lt 1536) { return (Confirm-Commit $commit) }
    $users = @(Select-CardUsers (Get-GpuMemoryUsers 300) $cardMb ([int]$hw.VramGb * 1024))
    if ($users.Count -eq 0) { return (Confirm-Commit $commit) }
    $closable = @($users | Where-Object { $_.Name -in $script:VramClosable })
    $browsers = @($users | Where-Object { $_.Name -in $script:VramBrowsers })
    $nl = [Environment]::NewLine
    $lines = ($users | Select-Object -First 6 | ForEach-Object { '  • ' + $_.Name }) -join $nl
    Write-NebulaLog ('Vérification VRAM avant lancement : ' + $cardMb + ' Mo utilisés en tout; ' + (($users | ForEach-Object { $_.Name + ' ' + $_.Mb + ' Mo' }) -join ', '))
    $heavyText = Get-HeavyVramText $users
    if ($commit) { $heavyText = $(if ($heavyText) { $heavyText + $nl + $nl + $commit } else { $commit }) }
    if ($heavyText -and $closable.Count -eq 0) {
        $go = [System.Windows.MessageBox]::Show($script:Window,$heavyText + $nl + $nl + 'OK : lancer quand même.' + $nl + 'Annuler : revenir pour le fermer.','Libérer la mémoire vidéo',[System.Windows.MessageBoxButton]::OKCancel,[System.Windows.MessageBoxImage]::Warning)
        return ($go -eq [System.Windows.MessageBoxResult]::OK)
    }
    if ($closable.Count -eq 0) {
        if ($browsers.Count -gt 0) { Message ('Ces programmes gardent de la mémoire de ta carte graphique (' + [int]$hw.VramGb + ' Go) :' + $nl + $lines + $nl + $nl + 'Ferme ton navigateur avant de jouer : le jeu aura plus de mémoire vidéo, moins de saccades.') 'Mémoire vidéo' 'Information' }
        return $true
    }
    $text = 'Ta carte graphique (' + [int]$hw.VramGb + ' Go) a déjà ' + [Math]::Round($cardMb / 1024,1) + ' Go occupés avant le jeu. Programmes ouverts qui en utilisent :' + $nl + $lines + $nl + $nl + 'Oui : fermer ' + (($closable | ForEach-Object { $_.Name }) -join ' et ') + ' puis lancer (ils se rouvrent quand tu veux).' + $nl + 'Non : lancer sans rien fermer.' + $nl + 'Annuler : ne pas lancer.'
    if ($browsers.Count -gt 0) { $text += $nl + $nl + 'Ton navigateur n''est pas fermé (tu perdrais tes onglets) : ferme-le toi-même pour encore plus de mémoire.' }
    if ($heavyText) { $text += $nl + $nl + $heavyText }
    $answer = [System.Windows.MessageBox]::Show($script:Window,$text,'Libérer la mémoire vidéo',[System.Windows.MessageBoxButton]::YesNoCancel,[System.Windows.MessageBoxImage]::Question)
    if ($answer -eq [System.Windows.MessageBoxResult]::Cancel) { return $false }
    if ($answer -eq [System.Windows.MessageBoxResult]::Yes) {
        foreach ($e in $closable) {
            foreach ($id in $e.Ids) { try { Stop-Process -Id $id -ErrorAction Stop } catch { } }
            Get-Process -Name $e.Name -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Kill() } catch { } }
        }
        Write-NebulaLog ('Mémoire vidéo : fermés avant le lancement (choix de l''utilisateur) : ' + (($closable | ForEach-Object { $_.Name }) -join ', '))
    }
    return $true
}

function Write-NebulaLog([string]$Text) {
    try {
        New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
        $clean = $Text.Replace($env:USERPROFILE,'%USERPROFILE%')
        $path = Join-Path $script:LogPath 'nebula.log'
        if ((Test-Path -LiteralPath $path) -and (Get-Item -LiteralPath $path).Length -gt 1MB) { Move-Item -LiteralPath $path -Destination ($path + '.previous') -Force }
        [System.IO.File]::AppendAllText($path,(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $clean + [Environment]::NewLine,$script:Utf8NoBom)
    } catch { }
}
function Message([string]$Text,[string]$Title='Nebula Launcher',[string]$Icon='Information') {
    $image=switch($Icon) {
        'Warning' { [System.Windows.MessageBoxImage]::Warning }
        'Error' { [System.Windows.MessageBoxImage]::Error }
        default { [System.Windows.MessageBoxImage]::Information }
    }
    [void][System.Windows.MessageBox]::Show($script:Window,$Text,$Title,[System.Windows.MessageBoxButton]::OK,$image)
}

function Save-LocalSettings {
    Save-Json $script:LocalConfigPath $script:LocalSettings
}

function Test-ExistingVodkaPipelineCache([string]$CacheDir) {
    if ([string]::IsNullOrWhiteSpace($CacheDir)) { return $false }
    $pipelineIndex = Join-Path $CacheDir 'pipelines\created-pipelines.bin'
    if (-not (Test-Path -LiteralPath $pipelineIndex -PathType Leaf)) { return $false }
    try { return [bool]((Get-Item -LiteralPath $pipelineIndex).Length -gt 0) } catch { return $false }
}

function Get-VodkaSharedEnvironment {
    $engineFolders = Get-EngineFolders
    $launch = $script:Config.launch
    $iniNow = Read-Ini $script:SettingsPath
    $xessFg = $null
    if ([string]$iniNow.frame_generator -eq 'xess' -and [string]$iniNow.frame_generation -match '^([2-4])x$') { $xessFg = $Matches[1] }
    $mfgPath = Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll'
    $streamline = Join-Path $script:CoreRoot 'streamline'
    $modsDir = [string]$script:LocalSettings.modsDirectory
    $environment = [ordered]@{
        LARP_LOG='info'; NO_COLOR='1'
        LARP_GAME_DIR=[string]$script:Config.paths.gameDir
        LARP_CACHE_DIR=[string]$engineFolders.Cache
        LARP_SHADER_REPLACE=[string]$engineFolders.Shaders
        LARP_DATA_DIR=[string]$script:Config.paths.dataDir
        LARP_DLSS_PATH=(Join-Path $script:CoreRoot 'dlss')
        LARP_FSR_PATH=(Join-Path $script:CoreRoot 'fsr')
        LARP_XESS_PATH=(Join-Path $script:CoreRoot 'xess')
        LARP_STREAMLINE_DIR=$(if(Test-Path -LiteralPath $streamline){$streamline}else{$null})
        # XeSS frame generation replaces the DLSS multi-frame unlocker, as in the official launcher.
        LARP_MFG_UNLOCKER=$(if(-not $xessFg -and $launch.useMfgUnlocker -and (Test-Path -LiteralPath $mfgPath)){$mfgPath}else{$null})
        LARP_RESOLUTION=$(Get-LaunchResolution $launch)
        LARP_RT=$(if([string]$launch.rt -eq 'off'){'off'}else{'hardware'})
        # DLSS 5 look (Nebula Engine 0.8.3+nr): the engine keeps the model's local tone at 0; Streamline's own default is 1.
        # 16x anisotropic filtering of the title's repeating surfaces (Nebula Engine, opt-in; adapted from the engine PR #4136).
        # Nebula Engine 0.9.1+: 16x by default; only « Filtres du jeu » is sent. Older engines read only '16'.
        LARP_ANISOTROPY=$(if([string]$launch.anisotropy -eq 'off'){'0'}elseif(-not ((Get-Command Test-EngineFeature -ErrorAction SilentlyContinue) -and (Test-EngineFeature 'for the Nebula launcher (built on Tequila')) -and [string]$launch.anisotropy -eq '16'){'16'}else{$null})
        # Nebula Engine 0.9.1+ uses NVIDIA's value (1) by default; older engines get it sent.
        LARP_NR_LOCAL_TONE=$(switch([string]$launch.nrLook){'balanced'{'0.5'}'discreet'{'0'}default{ if ((Get-Command Test-EngineFeature -ErrorAction SilentlyContinue) -and (Test-EngineFeature 'for the Nebula launcher (built on Tequila')) { $null } else { '1' } }})
        LARP_ULTRAWIDE=$(if($launch.ultrawide){'1'}else{'0'})
        LARP_MODS_DIR=$(if(-not [string]::IsNullOrWhiteSpace($modsDir)){$modsDir}else{$null})
        LARP_NO_MODS=$(if(-not $script:LocalSettings.modsEnabled){'1'}else{$null})
        LARP_MIP_BIAS=$(if(-not [string]::IsNullOrWhiteSpace([string]$launch.mipBias) -and [string]$launch.mipBias -ne 'default'){[string]$launch.mipBias}else{$null})
        # « 1 » writes a text for each draw and turns off barrier folding and late list closes; « hw » keeps the crash report without that.
        LARP_D3D12_DRED=$(if($launch.gpuCrashDiagnostics){'hw'}else{$null})
        LARP_DLSS_INT8=$(if(-not [string]::IsNullOrWhiteSpace([string]$launch.dlssInt8) -and [string]$launch.dlssInt8 -ne 'off'){[string]$launch.dlssInt8}else{$null})
        LARP_DLSS_INT8_DIR=$(if(-not [string]::IsNullOrWhiteSpace([string]$launch.dlssInt8) -and [string]$launch.dlssInt8 -ne 'off'){Join-Path $script:CoreRoot 'dlss-int8'}else{$null})
        # PlayStation input (the engine 0.7.0+): Native wins over SDL in the runtime, so SDL resets the HID preference.
        LARP_DUALSENSE=$(switch([string]$launch.dsInput){'native'{'native'}'sdl'{'auto'}default{$null}})
        LARP_DS_SDL=$(switch([string]$launch.dsInput){'native'{'0'}'sdl'{'1'}default{$null}})
    }
    return [pscustomobject]@{ Environment=$environment; XessFg=$xessFg }
}

function Invoke-PipelinePrewarm {
    $script:PipelinePrepStatus = 'Préparation Nebula Engine des pipelines prête.'
    if (-not (Test-Path -LiteralPath $script:CorePath) -or -not (Test-Path -LiteralPath $script:GameExe)) { $script:PipelinePrepStatus = 'Nebula Engine ou jeu non configuré; préparation ignorée.'; return }
    $cacheDir = [string](Get-EngineFolders).Cache
    if ([string]::IsNullOrWhiteSpace($cacheDir)) { $script:PipelinePrepStatus = 'Cache Nebula Engine introuvable; compilation à la demande.'; return }
    try { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null } catch { $script:PipelinePrepStatus = 'Cache Nebula Engine inaccessible; compilation à la demande.'; return }
    $gameStamp = 'unknown'
    try { $gameStamp = [string](Get-Item -LiteralPath $script:GameExe).LastWriteTimeUtc.Ticks } catch { }
    $coreStamp = 'unknown'
    try { $coreStamp = [string](Get-Item -LiteralPath $script:CorePath).LastWriteTimeUtc.Ticks } catch { }
    $mode = [string]$script:Config.launch.shaderPrepMode
    if ($mode -notin @('full','balanced','fast')) { $mode = 'balanced' }
    $vodkaPrepVersion = [version]'0.0.0'
    [void][version]::TryParse([string]$script:VodkaVersion,[ref]$vodkaPrepVersion)
    $effectiveMode = if ($vodkaPrepVersion -ge [version]'0.7.0') { $mode } else { 'full' }
    $signature = $script:HardwareProfile.GpuName + '|' + $script:HardwareProfile.DriverVersion + '|' + $gameStamp + '|' + $coreStamp + '|' + $effectiveMode
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $key = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($signature)))).Replace('-','').Substring(0,16) } finally { $sha.Dispose() }
    $marker = Join-Path $cacheDir ('.nebula-pipelines-' + $key + '.ready')
    if (Test-Path -LiteralPath $marker) { $script:PipelinePrepStatus = 'Pipelines déjà préparés pour ce GPU, ce pilote et cette version du jeu.'; return }
    if (Test-ExistingVodkaPipelineCache -CacheDir $cacheDir) {
        try { [IO.File]::WriteAllText($marker,('Cache Nebula Engine existant détecté le ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine),[Text.UTF8Encoding]::new($false)) } catch { }
        $script:PipelinePrepStatus = 'Cache Nebula Engine existant réutilisé; seuls les éléments manquants seront compilés.'
        return
    }
    if ((Get-GameProcess).Count -gt 0) { $script:PipelinePrepStatus = 'Préparation ignorée car le jeu tourne déjà; compilation à la demande.'; return }
    $prepInfo = [pscustomobject]@{
        CorePath=$script:CorePath; CoreRoot=$script:CoreRoot; GameDir=[string]$script:Config.paths.gameDir
        DataDir=[string]$script:Config.paths.dataDir; CacheDir=$cacheDir; Jobs=[int]$script:HardwareProfile.CompileJobs; Mode=$effectiveMode; Version=[string]$vodkaPrepVersion
        LogDir=$script:LogPath; Marker=$marker; Environment=(Get-VodkaSharedEnvironment).Environment
    }
    New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $outLog = Join-Path $script:LogPath ('pipeline-prewarm-' + $stamp + '.stdout.log')
    $errLog = Join-Path $script:LogPath ('pipeline-prewarm-' + $stamp + '.stderr.log')
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Nebula - Préparation des pipelines'
    $form.Width = 560; $form.Height = 170; $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedDialog'
    $form.ControlBox = $false; $form.MaximizeBox = $false; $form.MinimizeBox = $false; $form.TopMost = $true
    $label = New-Object System.Windows.Forms.Label
    $label.Text = 'Préparation Nebula Engine ' + $effectiveMode + ' du cache shaders/pipelines. Le premier passage peut être long; le cache sera réutilisé ensuite.'
    $label.AutoSize = $false; $label.Left = 22; $label.Top = 20; $label.Width = 500; $label.Height = 54
    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Style = 'Marquee'; $bar.MarqueeAnimationSpeed = 24; $bar.Left = 22; $bar.Top = 88; $bar.Width = 500; $bar.Height = 22
    [void]$form.Controls.Add($label); [void]$form.Controls.Add($bar)
    $worker = New-Object System.ComponentModel.BackgroundWorker
    $doWork = {
        param($sender,$eventArgs)
        try {
            if ([version]$prepInfo.Version -ge [version]'0.7.0') {
                # Same flags as the the engine 0.7.6 launcher: Full = --pipelines, Balanced = --prepare-mode balanced, Fast = none.
                $argsText = 'prepare-shaders "' + $prepInfo.GameDir + '"' + $(switch($prepInfo.Mode){'balanced'{' --prepare-mode balanced'}'fast'{''}default{' --pipelines'}})
            } else {
                $argsText = 'prepare-shaders --pipelines --jobs ' + [string]$prepInfo.Jobs + ' "' + $prepInfo.GameDir + '"'
            }
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName = $prepInfo.CorePath; $psi.Arguments = $argsText; $psi.WorkingDirectory = $prepInfo.CoreRoot
            $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
            foreach ($key in $prepInfo.Environment.Keys) {
                if ($null -eq $prepInfo.Environment[$key]) { [void]$psi.EnvironmentVariables.Remove($key) } else { $psi.EnvironmentVariables[$key] = [string]$prepInfo.Environment[$key] }
            }
            $proc = [System.Diagnostics.Process]::Start($psi)
            $stdoutTask = $proc.StandardOutput.ReadToEndAsync(); $stderrTask = $proc.StandardError.ReadToEndAsync()
            $proc.WaitForExit()
            $eventArgs.Result = [pscustomobject]@{ExitCode=$proc.ExitCode;Stdout=$stdoutTask.Result;Stderr=$stderrTask.Result;Error=''}
            $proc.Dispose()
        } catch { $eventArgs.Result = [pscustomobject]@{ExitCode=-1;Stdout='';Stderr='';Error=$_.Exception.Message} }
    }.GetNewClosure()
    $completed = {
        param($sender,$eventArgs)
        $result = $eventArgs.Result
        [IO.File]::WriteAllText($outLog,[string]$result.Stdout,[Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($errLog,([string]$result.Error + [Environment]::NewLine + [string]$result.Stderr),[Text.UTF8Encoding]::new($false))
        if ($result.ExitCode -eq 0) {
            [IO.File]::WriteAllText($prepInfo.Marker,((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine),[Text.UTF8Encoding]::new($false))
            $script:PipelinePrepStatus = if ($prepInfo.Mode -eq 'fast') { 'Shaders traduits; les pipelines non préparés seront compilés à la demande.' } else { 'Préparation ' + $prepInfo.Mode + ' terminée; cache spécifique au GPU et au pilote.' }
        } else {
            $script:PipelinePrepStatus = 'Précompilation indisponible; Nebula Engine compilera les pipelines à la demande.'
        }
        $form.Close()
    }.GetNewClosure()
    $worker.add_DoWork($doWork); $worker.add_RunWorkerCompleted($completed)
    $shown = { param($sender,$eventArgs) $worker.RunWorkerAsync() }.GetNewClosure()
    $form.add_Shown($shown)
    [System.Windows.Forms.Application]::Run($form)
    $worker.Dispose(); $form.Dispose()
}

function Start-GameDirect {
    if((Get-GameProcess).Count -gt 0){Message 'Le jeu tourne déjà. Ferme la session avant dʼen démarrer une autre.' 'Session en cours' 'Warning';return}
    if(Get-Process -Name 'vodka-launcher' -ErrorAction SilentlyContinue){Message 'L''ancien launcher Vodka est ouvert. Son site est abandonné et pourrait être repris par quelqu''un d''autre : ferme-le et supprime-le. Nebula n''en a pas besoin.' 'Ancien launcher ouvert' 'Warning';return}
    if(-not (Test-Path -LiteralPath $script:CorePath)){Message $script:EngineMissingText 'Il manque le moteur' 'Warning';[void](Select-EngineFile);return}
    if(-not (Test-Path -LiteralPath $script:GameExe)){Message "Exécutable du jeu introuvable : $script:GameExe" 'Préparation impossible' 'Error';return}
    if(-not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'D3D12'))){Message 'Runtime Direct3D 12 Nebula Engine manquant. Le lancement est arrêté pour éviter un échec immédiat.' 'Runtime manquant' 'Error';return}
    if(-not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'shader-replace'))){Message 'Le dossier shader-replace Nebula Engine manque. Réinstalle les fichiers du runtime avant de lancer.' 'Runtime incomplet' 'Error';return}
    if(-not [string]::IsNullOrWhiteSpace([string]$script:LocalSettings.modsDirectory) -and -not (Test-Path -LiteralPath $script:LocalSettings.modsDirectory)){Message 'Le dossier de mods externe nʼexiste plus. Corrige-le dans la page Mods.' 'Pré-vérification' 'Warning';return}
    if($script:Controls.ContainsKey('upscaler') -and (Get-ComboValue $script:Controls.upscaler) -eq 'dlss' -and -not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss'))){Message 'Runtime DLSS absent du dossier Nebula Engine. Vérifie les runtimes avant de lancer.' 'Runtime DLSS manquant' 'Error';return}
    if($script:Controls.ContainsKey('frame_generator') -and (Get-ComboValue $script:Controls.frame_generator) -eq 'dlss' -and (Get-ComboValue $script:Controls.frame_generation) -ne 'off' -and -not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'streamline'))){Message 'Streamline est absent. Installe ce runtime ou désactive Frame Generation avant de lancer.' 'Streamline manquant' 'Error';return}
    $frameSelection = if($script:Controls.ContainsKey('frame_generation')){Get-ComboValue $script:Controls.frame_generation}else{'off'}
    $frameGenerator = if($script:Controls.ContainsKey('frame_generator')){Get-ComboValue $script:Controls.frame_generator}else{'dlss'}
    $mfgPath = Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll'
    $mfgEnabled = $script:Controls.ContainsKey('useMfgUnlocker') -and [bool]$script:Controls.useMfgUnlocker.IsChecked -and (Test-Path -LiteralPath $mfgPath)
    $xeMfgReady = [string]$script:XeMfgStatus -like 'XeMFG prêt*'
    $frameGenSupported = $false
    if ($frameGenerator -eq 'dlss') { $frameGenSupported = [bool]($script:HardwareProfile.IsRtx40 -or $script:HardwareProfile.NativeMfg -or ($script:HardwareProfile.MfgUnlockerAvailable -and $mfgEnabled -and $xeMfgReady)) }
    elseif ($frameGenerator -eq 'fsr') { $frameGenSupported = [bool]$script:HardwareProfile.HasFsr }
    elseif ($frameGenerator -eq 'xess') { $frameGenSupported = [bool]($script:HardwareProfile.HasXeSsfG -and ($script:HardwareProfile.IsNvidiaRtx -or ($script:HardwareProfile.IsRadeonRdna2Plus -and $script:HardwareProfile.SupportsRadeonCore))) }
    if($frameSelection -ne 'off' -and -not $frameGenSupported) {
        Select-Combo $script:Controls.frame_generation 'off'
        Message 'Ce générateur ou ses runtimes ne sont pas confirmés pour cette carte et cette version de Nebula Engine. Nebula le désactive pour éviter un échec au démarrage.' 'Mode graphique compatible' 'Warning'
    } elseif($frameGenerator -eq 'dlss' -and $frameSelection -in @('3x','4x') -and -not ($script:HardwareProfile.NativeMfg -or ($script:HardwareProfile.MfgUnlockerAvailable -and (($mfgEnabled -and $xeMfgReady) -or (Test-MfgAuto))))) {
        Select-Combo $script:Controls.frame_generation '2x'
        Message 'Le mode multi-images choisi nécessite le MFG-Unlocker compatible ou une RTX 50 native. Nebula limite ce PC à 2×.' 'Frame Generation limitée' 'Warning'
    }
    $dlss5On = $script:Controls.ContainsKey('neural_rendering') -and (Get-ComboValue $script:Controls.neural_rendering) -eq 'on'
    # RTX 40: DLSS 5 and NVIDIA's own 2x work together once MFG-Unlocker is out; nothing to ask, F10 keeps both switches live.
    # Engine 1.3 and later: the player's 3x/4x is kept; the engine makes DLSS 5 wait above 2x and says so in F10.
    $dlss5Guarded = $dlss5On -and $script:HardwareProfile.IsRtx40 -and $frameGenerator -eq 'dlss' -and (Test-EngineDlss5Guard)
    if ($dlss5Guarded) {
        if ((Get-ComboValue $script:Controls.frame_generation) -in @('3x','4x')) { Write-NebulaLog 'DLSS 5 : en pause tant que la Frame Generation est au-dessus de 2x (protection de la carte).' }
    } elseif ($dlss5On -and $script:HardwareProfile.IsRtx40 -and (Test-Dlss5WithFrameGen '2x' $false) -and $frameGenerator -eq 'dlss') {
        if ((Get-ComboValue $script:Controls.frame_generation) -in @('3x','4x')) {
            Select-Combo $script:Controls.frame_generation '2x'
            Write-NebulaLog 'DLSS 5 : Frame Generation ramenée à 2x (au-dessus, le moteur met DLSS 5 en pause).'
        }
        $mfgEnabled = $false
    }
    if ($script:Controls.ContainsKey('neural_rendering') -and (Get-ComboValue $script:Controls.neural_rendering) -eq 'on' -and -not $dlss5Guarded -and -not (Test-Dlss5WithFrameGen (Get-ComboValue $script:Controls.frame_generation) $mfgEnabled)) {
        $fgAnswer = [System.Windows.MessageBox]::Show($script:Window,('DLSS 5 est activé, mais la Frame Generation (' + (Get-ComboValue $script:Controls.frame_generation) + ')' + $(if ($mfgEnabled) { ' et le MFG-Unlocker sont' } else { ' est' }) + ' aussi activés. Sur ta carte, Nebula Engine Beta met alors DLSS 5 en pause pour toute la partie (« paused for openNR with DLSS FG and MFG Unlocker ») : tu n''aurais pas DLSS 5.' + [Environment]::NewLine + [Environment]::NewLine + 'Oui : couper Frame Generation et MFG-Unlocker pour avoir DLSS 5.' + [Environment]::NewLine + 'Non : lancer quand même (sans DLSS 5).' + [Environment]::NewLine + 'Annuler : ne pas lancer.'),'DLSS 5 et Frame Generation',[System.Windows.MessageBoxButton]::YesNoCancel,[System.Windows.MessageBoxImage]::Warning)
        if ($fgAnswer -eq [System.Windows.MessageBoxResult]::Cancel) { return }
        if ($fgAnswer -eq [System.Windows.MessageBoxResult]::Yes) {
            Select-Combo $script:Controls.frame_generation 'off'
            if ($script:Controls.ContainsKey('useMfgUnlocker')) { $script:Controls.useMfgUnlocker.IsChecked = $false }
            Write-NebulaLog 'DLSS 5 : Frame Generation et MFG-Unlocker coupés avant le lancement (choix de l''utilisateur).'
        }
    }
    # DLSS 5 on 8 GB: fitted to the card by itself (this used to ask, and « Oui » turned DLSS 5 off).
    if ($dlss5On) {
        $now = @{}
        foreach ($key in @('neural_rendering','neural_rendering_scale','neural_rendering_passes','neural_rendering_preset','texture_detail')) { $now[$key] = $(if ($script:Controls.ContainsKey($key)) { Get-ComboValue $script:Controls[$key] } else { [string]$script:Ini[$key] }) }
        $fit = Get-Dlss5Fit $now ([int]$script:HardwareProfile.VramGb)
        foreach ($key in $fit.Keys) { if ($script:Controls.ContainsKey($key)) { Select-Combo $script:Controls[$key] $fit[$key] } }
        if ($fit.Count -gt 0) { Write-NebulaLog ('DLSS 5 calé sur ' + [int]$script:HardwareProfile.VramGb + ' Go : ' + ((@($fit.Keys) | ForEach-Object { $_ + ' = ' + $fit[$_] }) -join ', ')) }
    }
    if(-not (Invoke-VramPreflight)){return}
    Repair-MfgShortcuts
    if(-not (Save-CurrentSettings)){return}
    Invoke-PipelinePrewarm
    if($script:Controls.ContainsKey('modsEnabled')) {
        $script:LocalSettings.modsEnabled=[bool]$script:Controls.modsEnabled.IsChecked
        $script:LocalSettings.modsDirectory=[string]$script:Controls.modsDirectory.Text
        Save-LocalSettings
    }

    $ini=Read-Ini $script:SettingsPath
    $launch=$script:Config.launch
    $mfgPath=Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll'
    $shared=Get-VodkaSharedEnvironment
    $environment=[ordered]@{}
    foreach($key in $shared.Environment.Keys){ $environment[$key]=$shared.Environment[$key] }
    # Editions the user marked as owned in the the engine launcher (same Store IDs the official launcher sends).
    $owned=New-Object 'System.Collections.Generic.List[string]'
    if([bool]$launch.ultimateEdition){ [void]$owned.Add('9PN4LLBR8RCH') }
    if([bool]$launch.viceCityPack){ [void]$owned.Add('9PLVSSH8849X') }
    $ownedText=$(if($owned.Count -gt 0){$owned -join ','}else{$null})
    $playOnly=[ordered]@{
        LARP_MNK_BINDINGS=[string]$script:Config.paths.bindings
        LARP_XESS_FG=$shared.XessFg
        # Picture settings come from settings.ini in LARP_DATA_DIR (F10 can change them live); a variable would win over the file.
        LARP_FRAME_RATE=$null; LARP_UPSCALER=$null; LARP_UPSCALER_SCALE=$null; LARP_SHARPENING=$null
        LARP_FRAME_GENERATOR=$null; LARP_FRAME_GENERATION=$null; LARP_REFLEX=$null; LARP_TEXTURE_DETAIL=$null
        LARP_HDR=$null; LARP_DEPTH_OF_FIELD=$null; LARP_VIGNETTE=$null; LARP_AIM_VIGNETTE=$null; LARP_DARK_EDGES=$null; LARP_HEAT_HAZE=$null
        # Names older Nebula versions set that the engine does not read.
        LARP_RAY_TRACING=$null; LARP_MEMORY_SAVER=$null; LARP_ALLOW_TEARING=$null
        LARP_DLSS_PRESET=$(if($launch.dlssPreset -and $launch.dlssPreset -ne 'default' -and -not ([string]$launch.dlssPreset -match '^[A-E]$' -and (Test-EngineFeature 'LARP_PRESENT_GATE'))){[string]$launch.dlssPreset}else{$null})
        LARP_SUBRENDER_WORKERS=$(if([int]$launch.subrenderWorkers -ge 5){[string]$launch.subrenderWorkers}else{$null})
        LARP_KEEP_GRAPHICS_PIPELINES=$null
        LARP_ASYNC_COMPUTE=$(if($launch.asyncCompute){$null}else{'0'})
        LARP_LAZY_PIPELINES=$(if($launch.lazyPipelines){'1'}else{'0'})
        LARP_VSYNC=$(if($launch.vsync){'1'}else{$null})
        LARP_NO_TEARING=$(if($launch.allowTearing){$null}else{'1'})
        LARP_PERF_OVERLAY=$(if($launch.perfOverlay){if([string]$launch.perfOverlayMode -eq 'mini'){'mini'}else{'1'}}else{'0'})
        LARP_WEATHER_FIX=$(if($launch.weatherFix){'1'}else{$null})
        LARP_WEATHER=$(if([string]$launch.weatherMode -eq 'varied' -and (Test-EngineFeature 'LARP_WEATHER_VARIANCE')){'varied'}else{$null})
        # Unset when on, as in the official launcher: '1' would force the PS5 rumble curve on Xbox pads too.
        LARP_DS_TRIGGERS=$(if($launch.dsTriggers){$null}else{'0'})
        LARP_PARACHUTE_GUARD=$(if($launch.parachuteGuard){'1'}else{$null})
        VODKA_BATCH_DETILE=$(if($launch.batchDetile){'1'}else{$null})
        VODKA_SCOPED_BARRIERS=$(if($launch.scopedBarriers){'1'}else{$null})
        LARP_RAIN_FIX=$(if($launch.rainFix){'1'}else{$null})
        LARP_HEAP_DIRECT=$(if($launch.heapDirect){'1'}else{$null})
        LARP_RECORD_PRIORITY=$(if($launch.recordPriority){'1'}else{$null})
        LARP_TEXTURE_AT_CACHE=$(if($launch.textureAtCache){'1'}else{$null})
        LARP_ADAPTIVE_MIP_LIMITS=$(if($launch.adaptiveMipLimits){'1'}else{$null})
        LARP_INSTANCE_LIST_GUARD=$(if($launch.instanceListGuard){'1'}else{$null})
        LARP_CARD_TIMES=$(if($launch.gpuTimes){'1'}else{$null})
        LARP_P11_SPLIT=$(if($launch.reflectionStripeFix){'0'}else{$null})
        LARP_DSTORAGE_PRIORITY=$(if($launch.dstoragePriorityMatch){'match'}else{$null})
        # Options of the official the engine launcher kept in this config (same field names): passed the same way.
        LARP_GAME_LANGUAGE=$(if(-not [string]::IsNullOrWhiteSpace([string]$launch.gameLanguage) -and [string]$launch.gameLanguage -ne 'auto'){[string]$launch.gameLanguage}else{$null})
        LARP_OWNED=$ownedText
        LARP_HIDE_PIPELINE_BANNER=$(if($launch.hidePipelineBanner){'1'}else{$null})
        LARP_DS_HAPTICS=$(if($null -ne $launch.dsHaptics -and -not $launch.dsHaptics){'0'}else{$null})
        LARP_DS_TRIGGER_STRENGTH=$(if([string]$ini.controller_trigger_strength -in @('','default') -and [string]$launch.dsTriggerStrength -in @('strong','medium','weak','off')){[string]$launch.dsTriggerStrength}else{$null})
        LARP_DS_LIGHTBAR=$(if(-not [string]::IsNullOrWhiteSpace([string]$launch.dsLightbar) -and [string]$launch.dsLightbar -ne 'dynamic'){[string]$launch.dsLightbar}else{$null})
        LARP_KEPT_MIPS_MB=$(if($launch.keptMipsMb -as [long]){[string]$launch.keptMipsMb}else{$null})
        LARP_DSTORAGE_CACHE_GB=$(if($null -ne $launch.dstorageCacheGb -and ($launch.dstorageCacheGb -as [long]) -ne $null){[string]$launch.dstorageCacheGb}else{$null})
        # Trial (1.32.0): with a file named essai-vram.txt beside runtime-config.json, the R11G11B10 targets share memory again,
        # about 200 MB less on the card (the log's « laid out » line says so). One blank: an empty list; unset, the engine isolates them.
        LARP_ALIAS_OWN=$(if(Test-Path -LiteralPath (Join-Path $script:AppDataPath 'essai-vram.txt') -PathType Leaf){' '}else{$null})
        LARP_OVERLAY_THEME=(Get-OverlayThemeEnv)
    }
    foreach($key in $playOnly.Keys){ $environment[$key]=$playOnly[$key] }
    if($null -eq [Environment]::GetEnvironmentVariable('LARP_MOUSE_RAW_THREAD','Process') -and (Test-TrueKeysInstalled ([string]$script:Config.paths.gameDir))){ $environment['LARP_MOUSE_RAW_THREAD']='0' }
    switch (Get-FrameGenLoad ([string]$ini.neural_rendering -eq 'on') ([string]$ini.frame_generation) ([string]$ini.frame_generator) ($null -ne $environment['LARP_MFG_UNLOCKER']) $(if ($script:HardwareProfile.IsRtx40) { Test-MfgAuto } else { Test-Path -LiteralPath $mfgPath }) $script:HardwareProfile (Test-EngineDlss5Guard) ([string]$launch.mfgMultiplier -in @('5','6'))) {
        'drop' { $environment['LARP_MFG_UNLOCKER'] = $null; Write-NebulaLog 'DLSS 5 : MFG-Unlocker laissé de côté pour cette partie, Frame Generation NVIDIA 2x gardée.' }
        'load' {
            $environment['LARP_MFG_UNLOCKER'] = $mfgPath
            # Loaded by itself, it follows the game's own choice: never a 5x/6x left in its file.
            try { $null = Set-MfgUnlockerChoice (Join-Path $script:CoreRoot 'RTXMFG-Universal.json') $true $(if ([string]$ini.frame_generation -match '^([2-4])x$') { [int]$Matches[1] } else { 2 }) (Join-Path $script:ConfigBackupPath ('mfg-settings-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')) } catch { Write-NebulaLog ('MFG-Unlocker : fichier de choix non écrit : ' + $_.Exception.Message) }
            Write-NebulaLog 'MFG-Unlocker chargé : Frame Generation 2x, 3x et 4x au choix dans F10.'
        }
    }
    # Tequila's own default lets DLSS 5 run above 2x, a known GPU hang on RTX 20/30/40: the guard is always asked for.
    $environment['LARP_NR_DIRECT_LEGACY'] = '0'
    if ([string]$launch.mfgMultiplier -in @('5','6') -and $launch.useMfgUnlocker) { $environment['NEBULA_MFG_FIXED'] = [string]$launch.mfgMultiplier }
    # Values the engine would ignore are given their closest working equivalent for this session (the file is unchanged).
    $legacy=Get-LegacyConversion $ini
    foreach($key in $legacy.Environment.Keys){ $environment[$key]=[string]$legacy.Environment[$key] }
    if($legacy.Rt -eq 'off' -and [string]$launch.rt -ne 'off' -and [string]$ini.ray_tracing -eq 'off'){ $environment['LARP_RT']='off' }
    if($legacy.Notes.Count -gt 0){ Write-NebulaLog ('Conversion Nebula au lancement : ' + ($legacy.Notes -join ' | ')) }
    $guards=Get-EngineProtections ([string]$script:HardwareProfile.GpuName)
    foreach($key in $guards.Keys){ if($null -eq $environment[$key] -and $null -eq [Environment]::GetEnvironmentVariable($key,'Process')){ $environment[$key]=$guards[$key]; Write-NebulaLog ('Protection Nebula ajoutée au moteur : ' + $key + '=' + $guards[$key]) } }
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    try { Add-CareEnvironment $environment "vodka-$stamp.stderr.log" } catch { Write-NebulaLog ('Corrections non ajoutées : ' + $_.Exception.Message) }
    $oldEnvironment=@{}
    foreach($key in $environment.Keys) {
        $oldEnvironment[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
    }
    try {
        foreach($key in $environment.Keys) {
            if($null -eq $environment[$key]){[Environment]::SetEnvironmentVariable($key,$null,'Process')}
            else{[Environment]::SetEnvironmentVariable($key,[string]$environment[$key],'Process')}
        }
        New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
        $outLog=Join-Path $script:LogPath "vodka-$stamp.stdout.log"
        $errLog=Join-Path $script:LogPath "vodka-$stamp.stderr.log"
        $arguments='run "' + $script:GameExe + '" --execute --console ' + [string]$launch.console
        if($launch.streamBudget -as [long]){ $arguments += ' --stream-budget ' + [long]$launch.streamBudget }
        $reserve=[int]$launch.vramReserveMb
        if($launch.cardBudget -as [long]){ $arguments += ' --card-budget ' + [long]$launch.cardBudget }
        elseif($reserve -gt 0 -and [int]$script:HardwareProfile.VramGb -gt 0){ $arguments += ' --card-budget ' + ([int]$script:HardwareProfile.VramGb * 1024 - $reserve) }
        $arguments += ' --'
        if($launch.skipIntro){$arguments += ' -skipToIIS'}
        $process=Start-HiddenCore $script:CorePath $arguments $script:CoreRoot $outLog $errLog
        $priorityNote=''
        $priority=[string]$launch.gamePriority
        if($priority -in @('abovenormal','high')) {
            # Only the vodka.exe process Nebula just started is touched, and only for this session.
            try {
                $process.PriorityClass=$(if($priority -eq 'high'){[System.Diagnostics.ProcessPriorityClass]::High}else{[System.Diagnostics.ProcessPriorityClass]::AboveNormal})
                $priorityNote=[Environment]::NewLine + 'Priorité processeur : ' + $(if($priority -eq 'high'){'haute'}else{'au-dessus de la normale'})
            } catch { $priorityNote=[Environment]::NewLine + 'Priorité processeur non appliquée : ' + $_.Exception.Message }
        }
        Write-NebulaLog ("Lancement Nebula Engine PID {0} console={1} rt={2} priorité={3} upscaler={4} mode={5} fg={6}" -f $process.Id,[string]$launch.console,$environment.LARP_RT,$priority,[string]$ini.upscaler,[string]$ini.upscaler_mode,[string]$ini.frame_generation)
        if($priorityNote){ Write-NebulaLog ($priorityNote.Trim()) }
        try { Start-CareWatch $process } catch { Write-NebulaLog ('Bilan de fin de partie non armé : ' + $_.Exception.Message) }
        if($launch.fpsCounter){ try { Start-FpsCounter $process $errLog } catch { Write-NebulaLog ('Compteur FPS non démarré : ' + $_.Exception.Message) } }
        try { Set-NebulaCardUse $true } catch { }
        try { Compress-NebulaMemory } catch { }
        if($launch.autoMinimize){$script:Window.WindowState='Minimized'}
        else { Message ("Nebula a démarré le jeu directement avec le cœur Nebula Engine. PID " + $process.Id + $priorityNote + [Environment]::NewLine + "Journaux : " + $script:LogPath) 'Lancement direct' 'Information' }
    } catch {
        Message ("Échec du lancement direct : " + $_.Exception.Message) 'Lancement échoué' 'Error'
    } finally {
        foreach($key in $environment.Keys) {
            if($null -eq $oldEnvironment[$key]){[Environment]::SetEnvironmentVariable($key,$null,'Process')}
            else{[Environment]::SetEnvironmentVariable($key,[string]$oldEnvironment[$key],'Process')}
        }
    }
}

function Refresh-Saves {
    if($null -eq $script:SaveList){return}
    $script:SaveList.Items.Clear()
    New-Item -ItemType Directory -Path $script:SaveBackupPath -Force | Out-Null
    foreach($file in (Get-ChildItem -LiteralPath $script:SaveBackupPath -Filter 'GTA6-save-*.zip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)){
        $it=New-Object System.Windows.Controls.ListBoxItem
        $it.Content=('{0:dd/MM/yyyy HH:mm}  •  {1:N1} Mo' -f $file.LastWriteTime,($file.Length/1MB)); $it.Tag=$file.FullName
        [void]$script:SaveList.Items.Add($it)
    }
}

function Create-SaveBackup([switch]$Quiet) {
    if(-not (Test-Path -LiteralPath $script:SaveRoot)){Message "Dossier absent : $script:SaveRoot" 'Sauvegardes' 'Warning';return}
    if((Get-GameProcess).Count -gt 0){Message 'Ferme le jeu avant de créer une archive pour garantir un point de sauvegarde cohérent.' 'Jeu encore ouvert' 'Warning';return}
    if((Get-ChildItem -LiteralPath $script:SaveRoot -Recurse -File -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0){Message 'Aucune sauvegarde trouvée dans le dossier Nebula Engine.' 'Sauvegardes' 'Warning';return}
    try {
        New-Item -ItemType Directory -Path $script:SaveBackupPath -Force | Out-Null
        $name='GTA6-save-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip'
        $target=Join-Path $script:SaveBackupPath $name
        [System.IO.Compression.ZipFile]::CreateFromDirectory($script:SaveRoot,$target,[System.IO.Compression.CompressionLevel]::Optimal,$false)
        Refresh-Saves
        if(-not $Quiet){Message "Point de sauvegarde créé : $name"}
        return $target
    } catch { Message ("Échec de la sauvegarde : " + $_.Exception.Message) 'Sauvegarde échouée' 'Error' }
}

function Restore-SaveBackup {
    if($null -eq $script:SaveList.SelectedItem){Message 'Choisis une archive à restaurer.' 'Restauration' 'Warning';return}
    if((Get-GameProcess).Count -gt 0){Message 'Ferme le jeu avant de restaurer une sauvegarde.' 'Jeu encore ouvert' 'Warning';return}
    $answer=[System.Windows.MessageBox]::Show($script:Window,'La progression actuelle sera remplacée. Nebula va dʼabord créer une copie de sécurité. Continuer ?','Confirmer la restauration','YesNo','Warning')
    if($answer -ne 'Yes'){return}
    $sourceArchive=[string]$script:SaveList.SelectedItem.Tag
    $archive=Create-SaveBackup -Quiet
    if(-not $archive){return}
    try {
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
        $stage=$script:SaveRoot + '.restore-stage-' + $stamp
        $prior=$script:SaveRoot + '.before-restore-' + $stamp
        New-Item -ItemType Directory -Path $stage -Force | Out-Null
        Expand-Archive -LiteralPath $sourceArchive -DestinationPath $stage -Force
        if(Test-Path -LiteralPath $script:SaveRoot){[System.IO.Directory]::Move($script:SaveRoot,$prior)}
        try {[System.IO.Directory]::Move($stage,$script:SaveRoot)}
        catch {if(Test-Path -LiteralPath $prior){[System.IO.Directory]::Move($prior,$script:SaveRoot)};throw}
        Message 'Sauvegarde restaurée. Lʼétat précédent reste dans une archive et un dossier de retour.'
    } catch { Message ("Échec de restauration : " + $_.Exception.Message) 'Restauration échouée' 'Error' }
}

function Page-Saves {
    [void]$script:Stack.Children.Add((Header 'PROGRESSION / RESTORE POINTS' 'Tes sauvegardes, à lʼabri.' 'Archives locales du dossier de progression Nebula Engine.'))
    $card=Panel 22; $body=New-Object System.Windows.Controls.StackPanel
    [void]$body.Children.Add((Txt 'POINTS DE RESTAURATION' 15 '#EEF4FA' 'SemiBold'))
    $script:SaveList=New-Object System.Windows.Controls.ListBox; Set-RoundBox $script:SaveList; $script:SaveList.Height=250; $script:SaveList.Margin=[System.Windows.Thickness]::new(0,12,0,12)
    $script:SaveList.Background=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(24,24,28)); $script:SaveList.BorderThickness=[System.Windows.Thickness]::new(0); $script:SaveList.Padding=[System.Windows.Thickness]::new(8); $script:SaveList.Foreground=Brush '#E1EAF2'; $script:SaveList.BorderBrush=Brush '#2B3C4F'
    [void]$body.Children.Add($script:SaveList)
    $actions=New-Object System.Windows.Controls.WrapPanel
    [void]$actions.Children.Add((Button 'CRÉER UNE SAUVEGARDE' { Create-SaveBackup } $true))
    [void]$actions.Children.Add((Button 'RESTAURER LE POINT CHOISI' { Restore-SaveBackup }))
    [void]$actions.Children.Add((Button 'OUVRIR LES ARCHIVES' { Start-Process explorer.exe $script:SaveBackupPath }))
    [void]$body.Children.Add($actions)
    [void]$body.Children.Add((Txt 'Une restauration est bloquée pendant que le jeu tourne. Avant le remplacement, Nebula crée une archive de sécurité.' 11 '#A8B7C6'))
    [void]$body.Children.Add((Txt ('Source : ' + $script:SaveRoot) 9 '#73869A'))
    $card.Child=$body; [void]$script:Stack.Children.Add($card); Refresh-Saves
}

function Refresh-ModFiles {
    if($null -eq $script:ModsList){return}
    $script:ModsList.Items.Clear()
    if(-not (Test-Path -LiteralPath $script:ModsRoot)){
        $script:ModsList.Items.Add('Aucun dossier mods trouvé; il sera créé à la demande.') | Out-Null
        return
    }
    $files=@(Get-ChildItem -LiteralPath $script:ModsRoot -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.dll','.asi') })
    if($files.Count -eq 0){$script:ModsList.Items.Add('Aucun module .dll ou .asi détecté.') | Out-Null;return}
    foreach($file in $files){
        $label = $file.Extension.ToUpperInvariant() + '  •  ' + $file.Name
        $known = switch -Regex ($file.Name) { '^Zenix\.asi$' { 'menu Zenix ' + (Get-ZenixAsiVersion $file.FullName) } '^ViceHook\.dll$' { 'chargeur de Zenix' } '(?i)menyoo' { 'Menyoo' } '(?i)truekeys' { 'TrueKeys' } default { $null } }
        if (-not $known) { $v = [string]$file.VersionInfo.ProductName; if ($v) { $known = $v.Trim() + ' ' + [string]$file.VersionInfo.ProductVersion } }
        if ($known) { $label += '  —  ' + $known.Trim() }
        $label += '  •  ' + $file.LastWriteTime.ToString('dd/MM/yyyy')
        $script:ModsList.Items.Add($label) | Out-Null
    }
    foreach($dir in @(Get-ChildItem -LiteralPath $script:ModsRoot -Directory -ErrorAction SilentlyContinue)){ $script:ModsList.Items.Add(('DOSSIER  •  ' + $dir.Name + '  —  ' + @(Get-ChildItem -LiteralPath $dir.FullName -Recurse -File -ErrorAction SilentlyContinue).Count + ' fichier(s) de données')) | Out-Null }
}

function Get-ModSummary {
    if (-not (Test-Path -LiteralPath $script:ModsRoot)) { return 'aucun dossier mods' }
    $files = @(Get-ChildItem -LiteralPath $script:ModsRoot -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.dll','.asi') })
    if ($files.Count -eq 0) { return 'aucun mod' }
    $zen = $files | Where-Object Name -EQ 'Zenix.asi' | Select-Object -First 1
    return ($files.Count.ToString() + ' module(s)' + $(if ($zen) { ' dont Zenix ' + (Get-ZenixAsiVersion $zen.FullName) } else { '' }))
}

$script:ZenixVersionCache = @{}
# While the game runs, Nebula's window is drawn by the processor: its share of the card goes back to the game.
function Set-NebulaCardUse([bool]$Release) {
    $handle = [Windows.Interop.WindowInteropHelper]::new($script:Window).Handle
    $source = if($handle -ne [IntPtr]::Zero){ [Windows.Interop.HwndSource]::FromHwnd($handle) }
    if($null -eq $source -or $null -eq $source.CompositionTarget){ return }
    $source.CompositionTarget.RenderMode = $(if($Release){[Windows.Interop.RenderMode]::SoftwareOnly}else{[Windows.Interop.RenderMode]::Default})
}
function Compress-NebulaMemory {
    if (-not ('NebulaMemory' -as [type])) {
        Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class NebulaMemory { [DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr h); }'
    }
    $before = [Diagnostics.Process]::GetCurrentProcess().WorkingSet64
    [GC]::Collect(); [GC]::WaitForPendingFinalizers(); [GC]::Collect()
    [void][NebulaMemory]::EmptyWorkingSet([Diagnostics.Process]::GetCurrentProcess().Handle)
    $proc = [Diagnostics.Process]::GetCurrentProcess(); $proc.Refresh()
    Write-NebulaLog ('RAM de Nebula rendue à Windows pendant le jeu : {0:N0} Mo -> {1:N0} Mo' -f ($before / 1MB),($proc.WorkingSet64 / 1MB))
}

function Get-ZenixAsiVersion([string]$Path) {
    # Zenix (Kerosene base) embeds "KEROSENE-VERSION:x.y.z:" in its binary.
    try {
        $item = Get-Item -LiteralPath $Path -ErrorAction Stop
        $stamp = $item.FullName + '|' + $item.Length + '|' + $item.LastWriteTimeUtc.Ticks
        if ($script:ZenixVersionCache.ContainsKey($stamp)) { return $script:ZenixVersionCache[$stamp] }
        $found = $null
        $stream = [IO.File]::Open($item.FullName,'Open','Read','ReadWrite')
        try {
            $buffer = New-Object byte[] 1048576; $tail = ''
            while (($read = $stream.Read($buffer,0,$buffer.Length)) -gt 0) {
                $chunk = $tail + [Text.Encoding]::ASCII.GetString($buffer,0,$read)
                $m = [regex]::Match($chunk,'KEROSENE-VERSION:([0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?):')
                if ($m.Success) { $found = $m.Groups[1].Value; break }
                $tail = $chunk.Substring([Math]::Max(0,$chunk.Length - 48))
            }
        } finally { $stream.Dispose() }
        $script:ZenixVersionCache = @{ $stamp = $found }
        return $found
    } catch { }
    return $null
}

function Update-ZenixStatus {
    if($null -eq $script:ZenixStatusText){return}
    $asi=Join-Path $script:ModsRoot 'Zenix.asi'
    $hook=Join-Path $script:ModsRoot 'ViceHook.dll'
    $data=Join-Path $script:ModsRoot 'Zenix'
    $asiExpected=[string]$script:ZenixAsiSha256
    $hookExpected=[string]$script:ViceHookSha256
    if($asiExpected -notmatch '^[0-9a-fA-F]{64}$' -or $hookExpected -notmatch '^[0-9a-fA-F]{64}$') {
        $script:ZenixStatusText.Text='Le paquet autonome n''est pas inclus dans cette version de Nebula.'
        return
    }
    if((Test-Path -LiteralPath $asi -PathType Leaf) -and (Test-Path -LiteralPath $hook -PathType Leaf) -and (Test-Path -LiteralPath $data -PathType Container)) {
        try {
            if((Get-FileSha256 $asi) -ieq $asiExpected -and (Get-FileSha256 $hook) -ieq $hookExpected) {
                $script:ZenixStatusText.Text='Installé • Zenix ' + $script:ZenixVersion + ' • Zenix.asi et ViceHook vérifiés (SHA-256).'
                return
            }
            $installedVersion=Get-ZenixAsiVersion $asi
            $script:ZenixStatusText.Text='Zenix ' + $(if($installedVersion){$installedVersion}else{'de version inconnue'}) + ' est installé; Nebula contient Zenix ' + $script:ZenixVersion + '. Le bouton ci-dessous le remplace après sauvegarde.'
            return
        } catch { $script:ZenixStatusText.Text='Zenix est présent; la vérification SHA-256 a échoué.'; return }
    }
    $script:ZenixStatusText.Text='Pas encore installé dans le dossier mods de Nebula Engine.'
}

function Install-ZenixStandalone {
    $packageHash=[string]$script:ZenixPackageSha256
    $asiExpected=[string]$script:ZenixAsiSha256
    $hookExpected=[string]$script:ViceHookSha256
    if($packageHash -notmatch '^[0-9a-fA-F]{64}$' -or $asiExpected -notmatch '^[0-9a-fA-F]{64}$' -or $hookExpected -notmatch '^[0-9a-fA-F]{64}$') {
        Message 'Cette compilation Nebula ne contient pas le paquet Zenix autonome.' 'Zenix indisponible' 'Warning'; return
    }
    if(-not [bool]$script:LocalSettings.modsEnabled) {
        Message 'Le chargement des mods est désactivé dans Nebula. Aucun fichier n''a été installé; active-le puis réessaie.' 'Mods désactivés' 'Warning'; return
    }
    $processNames=@([IO.Path]::GetFileNameWithoutExtension($script:CorePath),[IO.Path]::GetFileNameWithoutExtension($script:GameExe)) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
    foreach($processName in $processNames) {
        if(Get-Process -Name $processName -ErrorAction SilentlyContinue) {
            Message 'Ferme le jeu et Nebula Engine avant d''installer Zenix. Aucun fichier n''a été modifié.' 'Jeu en cours' 'Warning'; return
        }
    }
    if(-not (Test-EnginePresent)) {
        Message ('Zenix s''installe dans le dossier du moteur. ' + $script:EngineMissingText) 'Nebula Engine introuvable' 'Warning'; return
    }
    $package=Join-Path $script:AppDataPath 'mods\ZenixPackage.zip'
    $packageHashFile=Join-Path $script:AppDataPath 'mods\ZenixPackage.sha256'
    if(-not (Test-Path -LiteralPath $package -PathType Leaf) -or -not (Test-Path -LiteralPath $packageHashFile -PathType Leaf)) {
        Message 'Le paquet Zenix intégré est incomplet. Mets à jour Nebula puis réessaie.' 'Paquet Zenix absent' 'Error'; return
    }
    if((Get-FileSha256 $package) -ine $packageHash -or (Get-Content -LiteralPath $packageHashFile -Raw).Trim() -ine $packageHash) {
        Message 'Le contrôle SHA-256 du paquet Zenix a échoué. Aucun fichier du jeu n''a été modifié.' 'Vérification Zenix' 'Error'; return
    }

    $staging=Join-Path $script:AppDataPath ('zenix-staging-' + [guid]::NewGuid().ToString('N'))
    try { Expand-Archive -LiteralPath $package -DestinationPath $staging -Force } catch {
        Message ('Impossible d''ouvrir le paquet Zenix : ' + $_.Exception.Message) 'Paquet Zenix invalide' 'Error'; return
    }
    try {
        $sourceAsi=Join-Path $staging 'mods\Zenix.asi'
        $sourceHook=Join-Path $staging 'mods\ViceHook.dll'
        $sourceData=Join-Path $staging 'mods\Zenix'
        if(-not (Test-Path -LiteralPath $sourceAsi -PathType Leaf) -or -not (Test-Path -LiteralPath $sourceHook -PathType Leaf) -or -not (Test-Path -LiteralPath $sourceData -PathType Container) -or
           (Get-FileSha256 $sourceAsi) -ine $asiExpected -or (Get-FileSha256 $sourceHook) -ine $hookExpected) {
            Message 'Le contenu du paquet Zenix ne correspond pas à ses empreintes. Aucun fichier du jeu n''a été modifié.' 'Paquet Zenix invalide' 'Error'; return
        }
        if(Test-Path -LiteralPath (Join-Path $script:ModsRoot 'Kerosene.asi') -PathType Leaf) {
            Message 'Un ancien Kerosene.asi est encore dans le dossier mods. Mets ce fichier de côté avant installation de Zenix, pour éviter deux menus basés sur la même base.' 'Menu en double' 'Warning'; return
        }

        New-Item -ItemType Directory -Path $script:ModsRoot -Force | Out-Null
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
        $backupRoot=Join-Path $script:CoreRoot ('Nebula-Zenix-backups\' + $stamp)
        $destAsi=Join-Path $script:ModsRoot 'Zenix.asi'
        $destHook=Join-Path $script:ModsRoot 'ViceHook.dll'
        foreach($file in @(@{Source=$sourceAsi;Destination=$destAsi},@{Source=$sourceHook;Destination=$destHook})) {
            $replaceBackup=$null
            if(Test-Path -LiteralPath $file.Destination -PathType Leaf) {
                if((Get-FileSha256 $file.Destination) -ieq (Get-FileSha256 $file.Source)){continue}
                New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
                $replaceBackup=Join-Path $backupRoot ([IO.Path]::GetFileName($file.Destination))
            }
            $stagedFile=$file.Destination + '.new'
            try {
                Copy-Item -LiteralPath $file.Source -Destination $stagedFile -Force
                if($replaceBackup){[IO.File]::Replace($stagedFile,$file.Destination,$replaceBackup)}else{[IO.File]::Move($stagedFile,$file.Destination)}
            } catch {
                if(Test-Path -LiteralPath $stagedFile -PathType Leaf){Remove-Item -LiteralPath $stagedFile -Force -ErrorAction SilentlyContinue}
                throw
            }
        }

        $destData=Join-Path $script:ModsRoot 'Zenix'
        foreach($file in Get-ChildItem -LiteralPath $sourceData -File -Recurse) {
            $relative=$file.FullName.Substring($sourceData.Length).TrimStart('\')
            $target=Join-Path $destData $relative
            if($relative -match '^locales\\[^\\]+\.ini$' -and (Test-Path -LiteralPath $target -PathType Leaf)) {
                # Merge new locale keys, preserving the user's existing translations and comments.
                $known=@{}
                foreach($line in [IO.File]::ReadAllLines($target)) {
                    $equals=$line.IndexOf('=')
                    if($equals -gt 0){$known[$line.Substring(0,$equals).Trim()]=$true}
                }
                $missing=@()
                foreach($line in [IO.File]::ReadAllLines($file.FullName)) {
                    $equals=$line.IndexOf('=')
                    if($equals -le 0){continue}
                    $key=$line.Substring(0,$equals).Trim()
                    if(-not $known.ContainsKey($key)){$missing+=$line;$known[$key]=$true}
                }
                if($missing.Count -gt 0) {
                    $localeBackup=Join-Path $backupRoot ('data\' + $relative)
                    New-Item -ItemType Directory -Path ([IO.Path]::GetDirectoryName($localeBackup)) -Force | Out-Null
                    Copy-Item -LiteralPath $target -Destination $localeBackup -Force
                    [IO.File]::AppendAllText($target,[Environment]::NewLine + [string]::Join([Environment]::NewLine,$missing),[Text.UTF8Encoding]::new($false))
                }
                continue
            }
            if(-not (Test-Path -LiteralPath $target -PathType Leaf)) {
                $parent=[IO.Path]::GetDirectoryName($target)
                New-Item -ItemType Directory -Path $parent -Force | Out-Null
                Copy-Item -LiteralPath $file.FullName -Destination $target
            }
        }

        $legacyPlugin=Join-Path $script:CoreRoot 'menyooStuff\plugins\Zenix.dll'
        $legacyHash='5ef42f50e104ad8843e07ac769c0c4628f29c7c92d8e3bc3d325d5ea36788818'
        if((Test-Path -LiteralPath $legacyPlugin -PathType Leaf) -and (Get-FileSha256 $legacyPlugin) -ieq $legacyHash) {
            New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
            Move-Item -LiteralPath $legacyPlugin -Destination (Join-Path $backupRoot 'Zenix-Menyoo-plugin.dll')
        }

        if((Get-FileSha256 $destAsi) -ine $asiExpected -or (Get-FileSha256 $destHook) -ine $hookExpected) {
            Message 'La vérification après copie a échoué. Les sauvegardes sont conservées.' 'Installation Zenix' 'Error'; return
        }
        Update-ZenixStatus
        Message 'Zenix autonome est installé dans le dossier mods du jeu. En jeu : F4 au clavier ou R1 + flèche gauche sur la manette; Insert ouvre le panneau de performances Zenix et F10 le panneau graphique Nebula. Au premier lancement Zenix, ViceHook.ini sera sauvegardé et son rechargement clavier Insert désactivé; le combo manette reste actif. Aucun réglage graphique ni fichier Menyoo n''a été modifié.' 'Zenix installé' 'Information'
    } finally {
        if(Test-Path -LiteralPath $staging){Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue}
    }
}
function Page-Mods {
    [void]$script:Stack.Children.Add((Header 'MODS / ZENIX' 'Tes mods, sous contrôle.' 'Nebula installe Zenix comme menu autonome en jeu, indépendant de Menyoo.'))
    $card=Panel 22; $body=New-Object System.Windows.Controls.StackPanel
    [void]$body.Children.Add((Txt 'ZENIX · MODE HISTOIRE' 15 '#EEF4FA' 'SemiBold'))
    $script:ZenixStatusText=Txt '' 11 '#A9B8C6'
    [void]$body.Children.Add($script:ZenixStatusText)
    [void]$body.Children.Add((Txt 'Zenix est un menu de jeu autonome pour le mode histoire, sans Menyoo. Il se charge depuis le dossier mods du moteur Nebula. Ouverture : F4 au clavier (ou la touche choisie dans mods\Zenix\settings.ini), R1 + flèche gauche à la manette. Insert affiche le panneau de performances Zenix, F10 ouvre le panneau graphique Nebula.' 10 '#A9B8C6'))
    $zenixButtons=New-Object System.Windows.Controls.WrapPanel
    [void]$zenixButtons.Children.Add((Button 'INSTALLER / METTRE À JOUR ZENIX' { Install-ZenixStandalone } $true))
    [void]$zenixButtons.Children.Add((Button 'OUVRIR LE DOSSIER MODS Nebula Engine' {
        New-Item -ItemType Directory -Path $script:ModsRoot -Force | Out-Null
        Start-Process explorer.exe $script:ModsRoot
    }))
    [void]$body.Children.Add($zenixButtons)

    [void]$body.Children.Add((Txt 'DOSSIER MODS Nebula Engine' 15 '#EEF4FA' 'SemiBold'))
    [void]$body.Children.Add((Txt ('Nebula Engine charge les fichiers .dll et .asi depuis : ' + $script:ModsRoot) 10 '#A9B8C6'))
    $script:ModsList=New-Object System.Windows.Controls.ListBox; Set-RoundBox $script:ModsList
    $script:ModsList.Height=190; $script:ModsList.Margin=[System.Windows.Thickness]::new(0,10,0,12)
    $script:ModsList.Background=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(24,24,28)); $script:ModsList.BorderThickness=[System.Windows.Thickness]::new(0); $script:ModsList.Padding=[System.Windows.Thickness]::new(8); $script:ModsList.Foreground=Brush '#E1EAF2'; $script:ModsList.BorderBrush=Brush '#2B3C4F'
    [void]$body.Children.Add($script:ModsList)
    $toggle=ToggleRow 'modsEnabled' 'Autoriser le chargement des mods' 'Désactiver pour lancer le jeu sans le chargeur de mods.' ([bool]$script:LocalSettings.modsEnabled)
    [void]$body.Children.Add($toggle)
    [void]$body.Children.Add((Txt 'Dossier de mods externe optionnel' 12 '#E1E9F1' 'SemiBold'))
    $pathRow=New-Object System.Windows.Controls.WrapPanel
    $pathBox=New-Object System.Windows.Controls.TextBox; Set-RoundBox $pathBox 10
    $pathBox.Text=[string]$script:LocalSettings.modsDirectory; $pathBox.Width=540; $pathBox.Height=34
    $pathBox.Margin=[System.Windows.Thickness]::new(0,5,8,8); $pathBox.Padding=[System.Windows.Thickness]::new(8,5,8,5)
    $pathBox.Background=[System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.Color]::FromRgb(24,24,28)); $pathBox.BorderThickness=[System.Windows.Thickness]::new(0); $pathBox.Foreground=Brush '#E8F0F7'; $pathBox.BorderBrush=Brush '#34485C'
    $script:Controls['modsDirectory']=$pathBox
    [void]$pathRow.Children.Add($pathBox)
    [void]$pathRow.Children.Add((Button 'CHOISIR…' {
        $dialog=New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description='Choisis un dossier supplémentaire pour les mods Nebula Engine.'
        if($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK){$pathBox.Text=$dialog.SelectedPath}
    }))
    [void]$body.Children.Add($pathRow)
    $buttons=New-Object System.Windows.Controls.WrapPanel
    [void]$buttons.Children.Add((Button 'ACTUALISER LA LISTE' { Refresh-ModFiles }))
    [void]$buttons.Children.Add((Button 'OUVRIR LE DOSSIER MODS' {
        New-Item -ItemType Directory -Path $script:ModsRoot -Force | Out-Null
        Start-Process explorer.exe $script:ModsRoot
    }))
    [void]$buttons.Children.Add((Button 'ENREGISTRER' {
        $script:LocalSettings.modsEnabled=[bool]$script:Controls.modsEnabled.IsChecked
        $script:LocalSettings.modsDirectory=[string]$script:Controls.modsDirectory.Text
        if(-not [string]::IsNullOrWhiteSpace($script:LocalSettings.modsDirectory) -and -not (Test-Path -LiteralPath $script:LocalSettings.modsDirectory)) {
            Message 'Le dossier externe indiqué est introuvable. Vérifie le chemin avant de sauvegarder.' 'Chemin invalide' 'Warning'; return
        }
        Save-LocalSettings; Message 'Options des mods enregistrées pour le prochain lancement.'
    } $true))
    [void]$body.Children.Add($buttons)
    [void]$body.Children.Add((Txt 'Zenix agit uniquement en mode histoire. La DLL Menyoo installée par une ancienne version de Nebula sera sauvegardée uniquement si son empreinte correspond exactement; tes configurations restent intactes.' 11 '#D1A889'))
    $card.Child=$body; [void]$script:Stack.Children.Add($card); Refresh-ModFiles; Update-ZenixStatus
}
function Get-SaveSummary([string]$DataDir) {
    $saves=Join-Path $DataDir '7952987A\saves'
    if (-not (Test-Path -LiteralPath $saves -PathType Container)) { return 'aucune sauvegarde' }
    $files=@(Get-ChildItem -LiteralPath $saves -File -Recurse -ErrorAction SilentlyContinue)
    if ($files.Count -eq 0) { return 'aucune sauvegarde' }
    $latest=($files | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime
    return ('{0} fichier(s) de sauvegarde, dernier le {1:dd/MM/yyyy HH:mm}' -f $files.Count,$latest)
}

function Switch-NebulaDataDir([string]$Target) {
    if ([string]::IsNullOrWhiteSpace($Target) -or -not (Test-Path -LiteralPath $Target -PathType Container)) { Message 'Ce dossier est introuvable. Rien nʼa été changé.' 'Dossier de données' 'Warning'; return }
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant de changer de dossier de données.' 'Jeu en cours' 'Warning'; return }
    $current=[string]$script:Config.paths.dataDir
    $question = 'Nebula utilisera désormais :' + [Environment]::NewLine + $Target + [Environment]::NewLine + [Environment]::NewLine + 'Sauvegardes de ce dossier : ' + (Get-SaveSummary $Target) + [Environment]::NewLine + 'Dossier actuel conservé tel quel : ' + $current + [Environment]::NewLine + [Environment]::NewLine + 'Aucun fichier nʼest copié, déplacé ni supprimé. Continuer ?'
    if ([System.Windows.MessageBox]::Show($script:Window,$question,'Changer de dossier de données','YesNo','Question') -ne 'Yes') { return }
    $backupDir=Join-Path $script:AppDataPath 'config-backups'
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    if (Test-Path -LiteralPath $script:ConfigPath) { Copy-Item -LiteralPath $script:ConfigPath -Destination (Join-Path $backupDir ('runtime-config-before-datadir-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')) }
    # Bindings follow the data folder only when they were the default file of the old folder.
    $oldBindings=[string]$script:Config.paths.bindings
    if ([string]::IsNullOrWhiteSpace($oldBindings) -or $oldBindings -ieq (Join-Path $current 'bindings.ini')) { $script:Config.paths | Add-Member -NotePropertyName bindings -NotePropertyValue (Join-Path $Target 'bindings.ini') -Force }
    $script:Config.paths | Add-Member -NotePropertyName previousDataDir -NotePropertyValue $current -Force
    $script:Config.paths | Add-Member -NotePropertyName dataDir -NotePropertyValue $Target -Force
    Save-Json $script:ConfigPath $script:Config
    $script:SettingsPath = Join-Path $Target '7952987A\settings.ini'
    $script:SaveRoot = Join-Path $Target '7952987A\saves'
    $script:Ini = Read-Ini $script:SettingsPath
    $script:DataDirDiverges = [bool]($script:VodkaLauncherDataDir -and ([IO.Path]::GetFullPath($script:VodkaLauncherDataDir).TrimEnd('\') -ine [IO.Path]::GetFullPath($Target).TrimEnd('\')))
    Write-NebulaLog ('Dossier de données changé : ' + $current + ' -> ' + $Target)
    Message ('Nebula utilise maintenant ' + $Target + '. Lʼancien dossier est intact; le bouton « Revenir » de la page Outils le rétablit.') 'Dossier de données'
    Set-Page 'tools'
}

function Add-HardwareProfile {
    $disabled=Panel 18; $d=New-Object System.Windows.Controls.StackPanel
    [void]$d.Children.Add((Txt 'PROFIL MATÉRIEL DÉTECTÉ' 13 '#FFBF98' 'Bold'))
    [void]$d.Children.Add((Txt $script:HardwareProfile.FeatureNote 11 '#A8B7C7'))
    [void]$d.Children.Add((Txt ('Détecté automatiquement • jeu : ' + [string]$script:Config.paths.gameDir + ' • ' + $script:EngineName + ' ' + $script:VodkaVersion + ' : ' + $script:CoreRoot + ' • mods : ' + (Get-ModSummary)) 10 '#929FB2'))
    $disabled.Child=$d; [void]$script:Stack.Children.Add($disabled)
    $limit=Panel 18; $limitBody=New-Object System.Windows.Controls.StackPanel
    [void]$limitBody.Children.Add((Txt ('PROFIL DISPONIBLE • ' + $script:HardwareProfile.Resolution + ' • FG ' + $script:HardwareProfile.FrameGeneration) 13 '#F0F5F9' 'SemiBold'))
    [void]$limitBody.Children.Add((Txt 'Nebula choisit un profil de lancement adapté au GPU détecté. Le jeu garde ses autres options; les changements sont sauvegardés avec retour arrière.' 11 '#B6C5D2'))
    $limit.Child=$limitBody; [void]$script:Stack.Children.Add($limit)
}

function Page-Tools {
    [void]$script:Stack.Children.Add((Header 'TOOLS / RUNTIME' 'Outils & chemins' 'Nebula installe, met à jour et vérifie le moteur et ses composants depuis cette page.'))
    $paths=Panel 20; $p=New-Object System.Windows.Controls.StackPanel
    [void]$p.Children.Add((Txt 'FICHIERS ACTIFS' 15 '#F0F5F9' 'SemiBold'))
    [void]$p.Children.Add((Txt ('Moteur Nebula ' + $script:VodkaVersion + ' • ' + (Split-Path -Parent $script:CorePath)) 10 '#BBC8D6'))
    [void]$p.Children.Add((Txt ('Jeu : ' + [string]$script:Config.paths.gameDir) 10 '#BBC8D6'))
    [void]$p.Children.Add((Txt ('Paramètres : ' + $script:SettingsPath) 10 '#BBC8D6'))
    [void]$p.Children.Add((Txt ('Sauvegardes : ' + $script:SaveRoot) 10 '#BBC8D6'))
    [void]$p.Children.Add((Button 'CHOISIR LE MOTEUR' { Set-Page 'engines' } $true))
    $paths.Child=$p; [void]$script:Stack.Children.Add($paths)
    Add-HardwareProfile
    $monPanel=Panel 20; $mp=New-Object System.Windows.Controls.StackPanel
    [void]$mp.Children.Add((Txt 'MONITEUR EN DIRECT' 15 '#F0F5F9' 'SemiBold'))
    [void]$mp.Children.Add((Txt 'Mis à jour toutes les 2 secondes, seulement tant que cette page est ouverte : il s''arrête quand tu changes de page ou réduis la fenêtre.' 10 '#8FA3B5'))
    $monText = Txt 'Lecture…' 12 '#E5EDF5'
    $monText.FontFamily = New-Object System.Windows.Media.FontFamily('Cascadia Mono, Consolas')
    [void]$mp.Children.Add($monText)
    $monPanel.Child=$mp; [void]$script:Stack.Children.Add($monPanel)
    Start-HwMonitor $monText
    $photoPanel=Panel 20; $pp=New-Object System.Windows.Controls.StackPanel
    [void]$pp.Children.Add((Txt 'MODE PHOTO (Nebula Engine Beta)' 15 '#F0F5F9' 'SemiBold'))
    $photoDir = Join-Path ([string]$script:Config.paths.dataDir) 'screenshots'
    $photoCount = 0; try { if (Test-Path -LiteralPath $photoDir) { $photoCount = @(Get-ChildItem -LiteralPath $photoDir -Filter *.png -File -ErrorAction Stop).Count } } catch { }
    [void]$pp.Children.Add((Txt ('Dans le mode photo du jeu, l''action de capture enregistre un PNG en pleine taille (converti en SDR si tu joues en HDR). Dossier : ' + $photoDir + ' • ' + $photoCount + ' photo(s).') 11 '#A89F96'))
    [void]$pp.Children.Add((Button 'OUVRIR MES PHOTOS' { $d = Join-Path ([string]$script:Config.paths.dataDir) 'screenshots'; if (Test-Path -LiteralPath $d) { Start-Process explorer.exe $d } else { Message 'Aucune photo pour l''instant : prends-en une avec l''action de capture du mode photo, le dossier sera créé par Nebula Engine.' 'Mode photo' } }))
    $photoPanel.Child=$pp; [void]$script:Stack.Children.Add($photoPanel)
    $themePanel=Panel 20; $tp=New-Object System.Windows.Controls.StackPanel
    [void]$tp.Children.Add((Txt 'APPARENCE DU LAUNCHER' 15 '#F0F5F9' 'SemiBold'))
    [void]$tp.Children.Add((Txt ('Thème actuel : ' + $(if ($script:UiTheme -eq 'ember') { 'Ember, le style sombre du launcher Nebula Engine' } else { 'Nebula Violet : planète, lueurs violettes et interface spatiale' }) + '. Le changement s''affiche au prochain démarrage de Nebula; il ne touche à aucun réglage du jeu.') 10 '#A8B7C6'))
    $themeButtons=New-Object System.Windows.Controls.WrapPanel
    [void]$themeButtons.Children.Add((Button 'EMBER • SOBRE' { Set-UiTheme 'ember' } ($script:UiTheme -eq 'ember')))
    [void]$themeButtons.Children.Add((Button 'NEBULA VIOLET • PLANÈTE' { Set-UiTheme 'hologramme' } ($script:UiTheme -ne 'ember')))
    [void]$tp.Children.Add($themeButtons)
    $themePanel.Child=$tp; [void]$script:Stack.Children.Add($themePanel)
    $rtPanel=Panel 20; $rt=New-Object System.Windows.Controls.StackPanel
    [void]$rt.Children.Add((Txt 'RUNTIMES : TOUS LES DLSS, FSR, XESS ET LE RESTE' 15 '#F0F5F9' 'SemiBold'))
    [void]$rt.Children.Add((Txt ('Contrôlés avec les empreintes SHA-256 fixées par ' + $script:EngineName + ' ' + $script:VodkaVersion + '. « Autre version » : fichier gardé tel quel, Nebula ne le remplace jamais.') 10 '#A8B7C6'))
    foreach ($row in @(Get-RuntimeOverview)) {
        $color = switch ($row.State) { 'vérifié' { '#78E0D3' } 'autre version' { '#FFD18D' } default { if ($row.Wanted) { '#EA7694' } else { '#7C91A6' } } }
        $tail = if ($row.State -eq 'absent' -and -not $row.Wanted) { 'inutile pour ta carte' } else { $row.State }
        [void]$rt.Children.Add((Txt ($row.Label + '  —  ' + $tail.ToUpperInvariant()) 11 $color 'SemiBold'))
        [void]$rt.Children.Add((Txt ('   ' + $row.Use) 10 '#A0ADBF'))
    }
    $rtButtons=New-Object System.Windows.Controls.WrapPanel; $rtButtons.Margin=[System.Windows.Thickness]::new(0,8,0,0)
    [void]$rtButtons.Children.Add((Button 'INSTALLER LES RUNTIMES MANQUANTS' { Install-MissingRuntimes } $true))
    [void]$rtButtons.Children.Add((Button 'REVÉRIFIER' { $script:RuntimeStatusCache=@{}; Set-Page 'tools' }))
    [void]$rt.Children.Add($rtButtons)
    $rtPanel.Child=$rt; [void]$script:Stack.Children.Add($rtPanel)
    $dataPanel=Panel 20; $d=New-Object System.Windows.Controls.StackPanel
    [void]$d.Children.Add((Txt 'DOSSIER DE DONNÉES (RÉGLAGES + SAUVEGARDES)' 14 '#F0F5F9' 'SemiBold'))
    [void]$d.Children.Add((Txt ('Nebula : ' + [string]$script:Config.paths.dataDir + ' • ' + (Get-SaveSummary ([string]$script:Config.paths.dataDir))) 10 '#BBC8D6'))
    if ($script:VodkaLauncherDataDir) {
        [void]$d.Children.Add((Txt ('Launcher Nebula Engine officiel : ' + $script:VodkaLauncherDataDir + ' • ' + (Get-SaveSummary $script:VodkaLauncherDataDir)) 10 '#BBC8D6'))
    }
    if ($script:DataDirDiverges) {
        [void]$d.Children.Add((Txt 'Les deux launchers utilisent des dossiers différents : le jeu lit donc dʼautres réglages et dʼautres sauvegardes selon le launcher utilisé. Tu peux faire pointer Nebula vers le dossier du launcher officiel. Aucune sauvegarde nʼest déplacée ni supprimée; le dossier actuel reste intact et tu peux revenir en arrière.' 10 '#FFD18D' 'SemiBold'))
        [void]$d.Children.Add((Button 'UTILISER LE DOSSIER DU LAUNCHER Nebula Engine' { Switch-NebulaDataDir $script:VodkaLauncherDataDir } $true))
    } else {
        [void]$d.Children.Add((Txt 'Nebula et le launcher Nebula Engine officiel partagent le même dossier, ou le launcher officiel nʼest pas configuré.' 10 '#A8B7C6'))
    }
    $previous=[string]$script:Config.paths.previousDataDir
    if (-not [string]::IsNullOrWhiteSpace($previous) -and (Test-Path -LiteralPath $previous -PathType Container) -and $previous -ine [string]$script:Config.paths.dataDir) {
        [void]$d.Children.Add((Button ('REVENIR À ' + $previous) { Switch-NebulaDataDir ([string]$script:Config.paths.previousDataDir) }))
    }
    $dataPanel.Child=$d; [void]$script:Stack.Children.Add($dataPanel)
    $health=Panel 20; $h=New-Object System.Windows.Controls.StackPanel
    [void]$h.Children.Add((Txt 'PRÉ-VÉRIFICATION DE LANCEMENT' 14 '#F0F5F9' 'SemiBold'))
    $runtimeChecks = New-Object 'System.Collections.Generic.List[object]'
    [void]$runtimeChecks.Add(@('Cœur Nebula Engine', $script:CorePath))
    [void]$runtimeChecks.Add(@('Exécutable du jeu', $script:GameExe))
    [void]$runtimeChecks.Add(@('Direct3D 12 runtime', (Join-Path $script:CoreRoot 'D3D12')))
    [void]$runtimeChecks.Add(@('Shader replacements', (Join-Path $script:CoreRoot 'shader-replace')))
    if ($script:HardwareProfile.IsNvidiaRtx) {
        [void]$runtimeChecks.Add(@('DLSS runtime', (Join-Path $script:CoreRoot 'dlss')))
        [void]$runtimeChecks.Add(@('Streamline', (Join-Path $script:CoreRoot 'streamline')))
        [void]$runtimeChecks.Add(@('MFG-Unlocker', (Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll')))
        [void]$runtimeChecks.Add(@('XeMFG (libxess_fg + libxell)', (Join-Path $script:CoreRoot 'mfg\RTXMFG-XeSS\libxess_fg.dll')))
    }
    if ($script:HardwareProfile.HasFsr) { [void]$runtimeChecks.Add(@('FSR runtime', (Join-Path $script:CoreRoot 'fsr'))) }
    if ($script:HardwareProfile.HasXeSsfG -and ($script:HardwareProfile.IsNvidiaRtx -or $script:HardwareProfile.IsRadeonRdna2Plus)) { [void]$runtimeChecks.Add(@('XeSS Frame Generation', (Join-Path $script:CoreRoot 'xess\libxess_fg.dll'))) }
    [void]$runtimeChecks.Add(@('Dossier de progression', $script:SaveRoot))
    foreach($check in $runtimeChecks) {
        $ok=Test-Path -LiteralPath $check[1]
        $state=if($ok){'PRÉSENT'}else{'ABSENT'}
        $color=if($ok){'#6FE0C8'}else{'#FF9D8F'}
        [void]$h.Children.Add((Txt ($state + '  •  ' + $check[0]) 10 $color 'SemiBold'))
    }
    [void]$h.Children.Add((Txt 'Cette vérification contrôle les chemins, pas lʼintégrité du jeu. Elle ne peut pas garantir zéro crash ni un nombre fixe de FPS.' 10 '#A8B7C6'))
    [void]$h.Children.Add((Txt ([string]$script:XeMfgStatus) 10 $(if([string]$script:XeMfgStatus -like 'XeMFG prêt*'){'#6FE0C8'}else{'#A8B7C6'})))
    [void]$h.Children.Add((Button 'OUVRIR LES JOURNAUX' {
        New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
        Start-Process explorer.exe $script:LogPath
    }))
    $health.Child=$h; [void]$script:Stack.Children.Add($health)
    $runtime=Panel 20; $r=New-Object System.Windows.Controls.StackPanel
    [void]$r.Children.Add((Txt 'TOUCHES EN JEU' 14 '#F0F5F9' 'SemiBold'))
    [void]$r.Children.Add((Txt ('F9  overlay performances Nebula Engine (FPS, VRAM)  •  F10  panneau Nebula Engine  •  F4 / R1 + ←  menu Zenix ' + $script:ZenixVersion + '  •  Insert  panneau performances Zenix  •  Alt+Entrée  plein écran fenêtré') 11 '#C1CEDA'))
    [void]$r.Children.Add((Txt 'Nebula utilise son moteur Nebula Engine, conserve les caches et lance directement le jeu.' 11 '#A8B7C6'))
    if ($script:HardwareProfile.IsRadeon) { [void]$r.Children.Add((Txt 'AMD Radeon RDNA 2+ : support expérimental dans Nebula Engine Beta. Profil FSR, Frame Generation FSR/XeSS 2× facultative; DLSS et Reflex restent indisponibles.' 11 '#FFBD96' 'SemiBold')) }
    $dlssVersion = $null
    try { $dlssVersion = (Get-Item -LiteralPath (Join-Path $script:CoreRoot 'dlss\nvngx_dlss.dll') -ErrorAction Stop).VersionInfo.FileVersion } catch { }
    $dlssNote = 'DLSS : Nebula Engine charge ' + $(if($dlssVersion){'nvngx_dlss ' + ($dlssVersion -replace ',\s*','.')}else{'aucun nvngx_dlss.dll trouvé'}) + '. DLSS 5 Neural Rendering (expérimental) : RTX 50 avec dlss\nvngx_dlssnr.dll signé NVIDIA, RTX 20/30/40 avec dlss-nr-compat\nvngx_dlssnr.dll (openNR, pilote 610.88+)' + $(if((Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss\nvngx_dlssnr.dll')) -or (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss-nr-compat\nvngx_dlssnr.dll'))){' (présent ici)'}else{' (absent ici : installable depuis Graphiques)'}) + '. Nebula ne remplace aucune DLL; il propose seulement les modes que Nebula Engine accepte (DLSS, préréglages K/L/M, Ray Reconstruction, Frame Generation 2× officielle sur RTX 40, 3×/4× via MFG-Unlocker non officiel).'
    [void]$r.Children.Add((Txt $dlssNote 11 '#FFBD96' 'SemiBold'))
    [void]$r.Children.Add((Button 'LANCER LE JEU DIRECT' { Start-GameDirect } $true))
    $runtime.Child=$r; [void]$script:Stack.Children.Add($runtime)
}

try {
    Read-VodkaConfig
    $script:VodkaVersion = Get-VodkaVersion
    $script:HardwareProfile = Get-HardwareProfile
    $script:LightUiReason = Test-LightUi; $script:LightUi = $null -ne $script:LightUiReason
    if ($script:LightUi) { Write-NebulaLog ('Mode léger du launcher : ' + $script:LightUiReason) }
    Initialize-NewInstallGraphics
    Ensure-XeMfgRuntime -GpuName ([string]$script:HardwareProfile.GpuName)
    New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
    $parsedVodkaVersion = [version]'0.0.0'
    if ([version]::TryParse([string]$script:VodkaVersion,[ref]$parsedVodkaVersion) -and $parsedVodkaVersion -lt [version]'0.6.3') { Invoke-PipelinePrewarm }
    elseif (Test-ExistingVodkaPipelineCache -CacheDir ([string](Get-EngineFolders).Cache)) { $script:PipelinePrepStatus = 'Cache Nebula Engine existant détecté; réutilisation active.' }
    else { $script:PipelinePrepStatus = 'Cache Nebula Engine vide; préparation des shaders avant la première session.' }
    [xml]$xaml=Convert-MainWindowXaml @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Nebula Launcher" Width="1320" Height="860" MinWidth="1080" MinHeight="700"
        WindowStartupLocation="CenterScreen" WindowStyle="None" ResizeMode="CanResizeWithGrip"
        AllowsTransparency="False" Background="#03050B" FontFamily="Segoe UI">
  <Window.Resources>
    <Style TargetType="{x:Type ScrollBar}">
      <Setter Property="Background" Value="Transparent"/>
      <Style.Triggers>
        <Trigger Property="Orientation" Value="Vertical">
          <Setter Property="Width" Value="12"/><Setter Property="MinWidth" Value="12"/>
          <Setter Property="Template">
            <Setter.Value>
              <ControlTemplate TargetType="{x:Type ScrollBar}">
                <Border Background="Transparent" CornerRadius="6" Margin="3,4,3,4">
                  <Track x:Name="PART_Track" IsDirectionReversed="True">
                    <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False"/></Track.DecreaseRepeatButton>
                    <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False"/></Track.IncreaseRepeatButton>
                    <Track.Thumb>
                      <Thumb MinHeight="36">
                        <Thumb.Template>
                          <ControlTemplate TargetType="{x:Type Thumb}">
                            <Border x:Name="Grip" CornerRadius="3" Background="#33FFFFFF"/>
                            <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Grip" Property="Background" Value="#66FFFFFF"/></Trigger></ControlTemplate.Triggers>
                          </ControlTemplate>
                        </Thumb.Template>
                      </Thumb>
                    </Track.Thumb>
                  </Track>
                </Border>
              </ControlTemplate>
            </Setter.Value>
          </Setter>
        </Trigger>
      </Style.Triggers>
    </Style>
  </Window.Resources>
  <Border BorderThickness="1" BorderBrush="#26242F" Background="#080711" SnapsToDevicePixels="True">
    <Grid ClipToBounds="True">
      <Image x:Name="HeroArt" Stretch="UniformToFill" Opacity="0.34" IsHitTestVisible="False" RenderOptions.BitmapScalingMode="HighQuality"/>
      <Rectangle x:Name="HoloGrid" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Canvas x:Name="HoloGlow" IsHitTestVisible="False" Opacity="0.26" ClipToBounds="True">
        <Ellipse Width="900" Height="520" Canvas.Left="420" Canvas.Top="-300">
          <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#408B6CFF" Offset="0"/><GradientStop Color="#008B6CFF" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
        </Ellipse>
        <Ellipse Width="700" Height="420" Canvas.Left="860" Canvas.Top="560">
          <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#30C05CFF" Offset="0"/><GradientStop Color="#00C05CFF" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
        </Ellipse>
      </Canvas>
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="232"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <Border Grid.Column="0" Background="#A8090814" BorderBrush="#24FFFFFF" BorderThickness="0,0,1,0">
          <Grid Margin="16,18,16,18">
            <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
            <StackPanel Orientation="Horizontal" Margin="2,0,0,26">
              <Image x:Name="LogoMark" Width="52" Height="52" Margin="-4,0,0,0" RenderOptions.BitmapScalingMode="HighQuality"/>
              <StackPanel Margin="10,0,0,0" VerticalAlignment="Center">
                <TextBlock Text="Nebula" Foreground="#FFFFFF" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="23" FontWeight="Bold"/>
                <TextBlock Text="Launcher __VERSION__" Foreground="#BDBACD" FontSize="11.5"/>
              </StackPanel>
            </StackPanel>
            <StackPanel x:Name="NavStack" Grid.Row="1"/>
            <StackPanel Grid.Row="2">
              <Grid Margin="6,0,4,18">
                <Grid.ColumnDefinitions><ColumnDefinition Width="62"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <StackPanel>
                  <Border Background="#1FFFFFFF" BorderBrush="#2EFFFFFF" BorderThickness="1" CornerRadius="5" HorizontalAlignment="Left" MinWidth="30" Height="20" Padding="6,0,6,0" Margin="0,0,0,5"><TextBlock Text="F9" Foreground="#F1EFFA" FontSize="11" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                  <Border Background="#1FFFFFFF" BorderBrush="#2EFFFFFF" BorderThickness="1" CornerRadius="5" HorizontalAlignment="Left" MinWidth="30" Height="20" Padding="6,0,6,0" Margin="0,0,0,5"><TextBlock Text="F10" Foreground="#F1EFFA" FontSize="11" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                  <Border Background="#1FFFFFFF" BorderBrush="#2EFFFFFF" BorderThickness="1" CornerRadius="5" HorizontalAlignment="Left" MinWidth="30" Height="20" Padding="6,0,6,0" Margin="0,0,0,5"><TextBlock Text="F4" Foreground="#F1EFFA" FontSize="11" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                  <Border Background="#1FFFFFFF" BorderBrush="#2EFFFFFF" BorderThickness="1" CornerRadius="5" HorizontalAlignment="Left" MinWidth="30" Height="20" Padding="6,0,6,0" Margin="0,0,0,5"><TextBlock Text="Insert" Foreground="#F1EFFA" FontSize="11" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                </StackPanel>
                <StackPanel Grid.Column="1">
                  <TextBlock Text="FPS et VRAM" Foreground="#BDBACD" FontSize="12" Height="20" Padding="0,2,0,0" Margin="0,0,0,5"/>
                  <TextBlock Text="Réglages en jeu" Foreground="#BDBACD" FontSize="12" Height="20" Padding="0,2,0,0" Margin="0,0,0,5"/>
                  <TextBlock Text="Menu Zenix" Foreground="#BDBACD" FontSize="12" Height="20" Padding="0,2,0,0" Margin="0,0,0,5"/>
                  <TextBlock Text="Perfs Zenix" Foreground="#BDBACD" FontSize="12" Height="20" Padding="0,2,0,0" Margin="0,0,0,5"/>
                </StackPanel>
              </Grid>
              <ContentControl x:Name="SidePlay"/>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,12,0,0">
                <Ellipse Width="7" Height="7" Fill="#8B6CFF" Margin="0,1,8,0" VerticalAlignment="Center"/>
                <TextBlock x:Name="SideState" Text="Jeu fermé" Foreground="#BDBACD" FontSize="12" VerticalAlignment="Center"/>
              </StackPanel>
            </StackPanel>
          </Grid>
        </Border>
        <Grid Grid.Column="1">
          <Grid.RowDefinitions><RowDefinition Height="50"/><RowDefinition Height="*"/><RowDefinition Height="32"/></Grid.RowDefinitions>
          <Border x:Name="HeaderDrag" Grid.Row="0" Panel.ZIndex="1" Background="#01000000">
            <Grid Margin="30,0,12,0">
              <TextBlock x:Name="HeaderState" Text="Nebula Engine" Foreground="#BDBACD" FontSize="12.5" VerticalAlignment="Center"/>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                <Button x:Name="MinBtn" Content="&#xE921;" ToolTip="Réduire" FontFamily="Segoe MDL2 Assets" Width="40" Height="32" Margin="0,0,4,0" Background="Transparent" Foreground="#CBC9D6" BorderBrush="Transparent" BorderThickness="0" FontSize="10"/>
                <Button x:Name="CloseBtn" Content="&#xE8BB;" ToolTip="Fermer" FontFamily="Segoe MDL2 Assets" Width="40" Height="32" Background="Transparent" Foreground="#CBC9D6" BorderBrush="Transparent" BorderThickness="0" FontSize="10"/>
              </StackPanel>
            </Grid>
          </Border>
          <ContentControl x:Name="PageHost" Grid.Row="1" ClipToBounds="True"/>
          <Grid Grid.Row="2" Margin="30,0,28,0">
            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock x:Name="FooterFacts" Foreground="#A3A0B4" FontSize="11.5" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="StatusText" Grid.Column="1" Text="Nebula prêt" Foreground="#BDBACD" FontSize="11.5" VerticalAlignment="Center" Margin="16,0,0,0"/>
          </Grid>
        </Grid>
      </Grid>
    </Grid>
  </Border>
</Window>
'@
    if ($script:LightUi) {
        # Small PCs: no endless blinking dot and no glow in the window itself.
        foreach ($n in @($xaml.SelectNodes('//*[local-name()="Ellipse.Triggers" or local-name()="Ellipse.Effect" or local-name()="TextBlock.Effect" or local-name()="Border.Effect"]'))) { [void]$n.ParentNode.RemoveChild($n) }
    }
    $reader=New-Object System.Xml.XmlNodeReader $xaml
    $script:Window=[System.Windows.Markup.XamlReader]::Load($reader)
    $workArea=[System.Windows.SystemParameters]::WorkArea
    $targetWidth=[Math]::Min(1320.0,$workArea.Width)
    $targetHeight=[Math]::Min(860.0,$workArea.Height)
    $script:Window.MinWidth=[Math]::Min(1080.0,$targetWidth)
    $script:Window.MinHeight=[Math]::Min(700.0,$targetHeight)
    $script:Window.Width=$targetWidth
    $script:Window.Height=$targetHeight
    $script:PageHost=$script:Window.FindName('PageHost')
    # Keep the space backdrop static and lightweight while idle.
    $gridLayer=$script:Window.FindName('HoloGrid'); if ($null -ne $gridLayer) { $gridLayer.Opacity = 0 }
    $glowLayer=$script:Window.FindName('HoloGlow'); if ($null -ne $glowLayer) { $glowLayer.Opacity = 0.55 }
    if ($script:UiTheme -eq 'ember') {
        foreach ($holoName in @('HoloGrid','HoloSweep')) { $holo = $script:Window.FindName($holoName); if ($null -ne $holo) { $holo.Visibility = 'Collapsed' } }
        $heroDim = $script:Window.FindName('HeroArt'); if ($null -ne $heroDim) { $heroDim.Opacity = 0.13 }
        $glowLayer = $script:Window.FindName('HoloGlow')
        if ($null -ne $glowLayer) {
            $glowLayer.Opacity = 0.75
            $tints = @(@(120,249,115,22),@(70,236,72,153))
            $k = 0
            foreach ($ellipse in @($glowLayer.Children)) {
                if ($k -ge $tints.Count) { break }
                $c = $tints[$k]; $rg = New-Object System.Windows.Media.RadialGradientBrush
                [void]$rg.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb($c[0],$c[1],$c[2],$c[3]),0))
                [void]$rg.GradientStops.Add([System.Windows.Media.GradientStop]::new([System.Windows.Media.Color]::FromArgb(0,$c[1],$c[2],$c[3]),1))
                $rg.Freeze(); $ellipse.Fill = $rg; $ellipse.Width = $ellipse.Width * 1.3; $ellipse.Height = $ellipse.Height * 1.4; $k++
            }
        }
    }
    $script:Emblem=$null; $emblemPath=Join-Path $script:AppDataPath 'assets\nebula-emblem.png'
    if(Test-Path -LiteralPath $emblemPath -PathType Leaf) {
        try {
            $em=New-Object System.Windows.Media.Imaging.BitmapImage
            $em.BeginInit(); $em.CacheOption=[System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad; $em.UriSource=[Uri]::new($emblemPath,[UriKind]::Absolute); $em.EndInit(); $em.Freeze()
            $script:Emblem=$em; $script:Window.Icon=$em
            foreach($n in @('LogoMark')) { $script:Window.FindName($n).Source=$em }
        } catch { Write-NebulaLog ('Logo illisible : ' + $_.Exception.Message) }
    }
    $heroImage=$script:Window.FindName('HeroArt')
    # 1.33.0: Nebula's own 3D scenery (made in Blender); Ember keeps its picture.
    $heroArtPath=Join-Path $script:AppDataPath 'assets\nebula-space.jpg'
    if ($script:UiTheme -eq 'ember' -or -not (Test-Path -LiteralPath $heroArtPath -PathType Leaf)) { $heroArtPath=Join-Path $script:AppDataPath 'assets\jason-lucia-robbery.jpg' }
    if(Test-Path -LiteralPath $heroArtPath -PathType Leaf) {
        $heroBitmap=New-Object System.Windows.Media.Imaging.BitmapImage
        $heroBitmap.BeginInit(); $heroBitmap.CacheOption=[System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $heroBitmap.DecodePixelWidth=$(if ($script:LightUi) { 1280 } else { 1920 })
        $heroBitmap.UriSource=[Uri]::new($heroArtPath,[UriKind]::Absolute); $heroBitmap.EndInit(); $heroBitmap.Freeze()
        $heroImage.Source=$heroBitmap
        [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($heroImage,[System.Windows.Media.BitmapScalingMode]::HighQuality)
    }
    $navStack=$script:Window.FindName('NavStack')
    $script:Window.FindName('MinBtn').Add_Click({$script:Window.WindowState='Minimized'})
    $script:Window.FindName('CloseBtn').Add_Click({$script:Window.Close()})
    $script:Window.FindName('HeaderDrag').Add_MouseLeftButtonDown({param($sender,$eventArgs) if($eventArgs.LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed){$script:Window.DragMove()}})
    foreach($entry in @(@('home','ACCUEIL',[char]0xE80F),@('engines','MOTEUR',[char]0xEC4A),@('graphics','GRAPHIQUES',[char]0xE7F8),@('saves','SAUVEGARDES',[char]0xE74E),@('mods','MODS',[char]0xE943),@('tools','OUTILS',[char]0xE90F))) {
        $name=$entry[0]; $button=Button $entry[1] {}
        $navContent=New-Object System.Windows.Controls.StackPanel; $navContent.Orientation='Horizontal'
        $navIcon=New-Object System.Windows.Controls.TextBlock; $navIcon.Text=[string]$entry[2]; $navIcon.FontFamily=[System.Windows.Media.FontFamily]::new('Segoe MDL2 Assets'); $navIcon.FontSize=14; $navIcon.HorizontalAlignment='Center'; $navIcon.VerticalAlignment='Center'
        $navTile=New-Object System.Windows.Controls.Border; $navTile.Width=30; $navTile.Height=30; $navTile.CornerRadius=[System.Windows.CornerRadius]::new(9); $navTile.Margin=[System.Windows.Thickness]::new(0,0,12,0); $navTile.Child=$navIcon
        $navLabel=New-Object System.Windows.Controls.TextBlock; $navLabel.Text=(ConvertTo-UiCase $entry[1]); $navLabel.FontSize=14; $navLabel.VerticalAlignment='Center'
        [void]$navContent.Children.Add($navTile); [void]$navContent.Children.Add($navLabel); $button.Content=$navContent; [System.Windows.Automation.AutomationProperties]::SetName($button,[string]$entry[1])
        $button.Effect=$null
        $button.HorizontalAlignment='Stretch'; $button.HorizontalContentAlignment='Left'; $button.Margin=[System.Windows.Thickness]::new(0,0,0,4); $button.Padding=[System.Windows.Thickness]::new(9,8,10,8)
        $handler={Set-Page $name}.GetNewClosure(); $button.Add_Click($handler)
        $script:NavButtons[$name]=$button; [void]$navStack.Children.Add($button)
    }
    $sidePlay=Button 'Jouer' { Start-GameDirect } $true; $sidePlay.FontSize=15; $sidePlay.HorizontalAlignment='Stretch'; $sidePlay.Margin=[System.Windows.Thickness]::new(0); $sidePlay.Padding=[System.Windows.Thickness]::new(18,13,18,13); $script:Window.FindName('SidePlay').Content=$sidePlay
    $script:Window.FindName('MinBtn').Template=$script:ModernButtonTemplate
    $script:Window.FindName('CloseBtn').Template=$script:ModernButtonTemplate
    Set-Page 'graphics'
    Set-Page 'home'
    try { Initialize-LauncherState } catch { Write-NebulaLog ('État du launcher non affiché : ' + $_.Exception.Message) }
    try { Initialize-Parallax } catch { Write-NebulaLog ('Parallaxe non active : ' + $_.Exception.Message) }
    try { Start-UpdateWatch } catch { Write-NebulaLog ('Mise à jour non vérifiée : ' + $_.Exception.Message) }
    [void]$script:Window.ShowDialog()
    Stop-HwMonitor
} catch {
    try {
        New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
        $failure=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine + $_.ToString() + [Environment]::NewLine + $_.ScriptStackTrace + [Environment]::NewLine
        [System.IO.File]::AppendAllText((Join-Path $script:AppDataPath 'startup-errors.log'),$failure,$script:Utf8NoBom)
    } catch { }
    [void][System.Windows.MessageBox]::Show(("Nebula ne peut pas démarrer :" + [Environment]::NewLine + $_.Exception.Message + [Environment]::NewLine + 'Détails : ' + (Join-Path $script:AppDataPath 'startup-errors.log')),'Nebula Launcher','OK','Error')
    exit 1
}
