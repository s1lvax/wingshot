# Tripo ledger: DRESS workstream (cap 300 credits)

Route note: there is no image generator in this session and no owner picture existed for these props when each call
was made, so they go from text (`tripo_text_to_model`, static-prop shortcut: texture, PBR and de-light in the same
call). A prop that has a picture in /home/ravn/.cache/wingshot-lab/owner/ takes the picture route instead.
Price per text prop: 35 (HD v3.5 text) + 10 (2K texture) + 5 (PBR) = 50.

| Date | Prop | Tool | Task id | Model id | Credits | Running total | Kept |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-28 | sandbag wall | tripo_text_to_model | 01a2bca5-10ba-7cd3-8f92-6cc8ebde1a44 | 01a2bca6-2404-740d-8d86-9fff8eefcea5 | 50 | 50 | kept (text route, submitted before the lead stopped text spending) |

From here on: picture route only (owner's concept pictures in /home/ravn/.cache/wingshot-lab/owner/concepts, four free
views checked, static-prop shortcut: texture, PBR and de-light in the multiview call). Cap raised to 420 by the lead.
Price: 30 (multiview HD v3.5) + 10 (2K) or 20 (4K) + 5 (PBR) = 45 or 55.

| 2026-12-28 | fountain (4K) | tripo_multiview_to_model | 01a2bcb6-83b8-7066-a2df-fda152b7f9af | 01a2bcb8-5675-77cd-98d1-e15648e856df | 55 | 105 | kept: matches the picture in the square (shots x1_fonte, 06_praca) |
| 2026-12-28 | funicular (4K) | tripo_multiview_to_model | 01a2bcc9-8b0b-73a4-bd86-6d80f15521a9 | 01a2bccb-2ef9-7ab6-b85e-9fb1643685f9 | 55 | 160 | kept: reads like the picture at the station (shot x5_funicular) |
| 2026-12-28 | market stall (2K, front and back views) | tripo_multiview_to_model | 01a2bcd3-748d-70c2-a042-9449efdc5ed1 | 01a2bcd4-7732-7041-a20f-152277b33c03 | 45 | 205 | kept: tiled stone counter in the market hall (shot 08_mercado) |

## CHARS: mantle and wall-run motion (cap 60 credits, motion only)

Presets checked first (`tripo_list_motion_presets`, biped, 101 presets): no vault, mantle or wall-run. `climb` is the
only near one and is a continuous climb, so the clips come from text (`tripo_text_to_motion`, 20) and, if they go onto
the Veto rig through Tripo, a retarget (10).

| Date | Clip | Tool | Task id | Asset id | Credits | Running total | Kept |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-28 | mantle | tripo_text_to_motion | 01a2bd57-3473-7e14-b349-ece52229e2ae | motion 01a2bd57-6d06-7e48-82f6-18e8bd3fd5d3 | 20 | 20 | kept: hangs from the ledge, pulls up, knee over, stands (2.0 s, played faster) |
| 2026-12-28 | wall-run (wall on the left), attempt A | tripo_text_to_motion | 01a2bd59-319c-7dad-b6a0-9aaba6ef9455 | motion 01a2bd59-674a-7e96-b215-cefb94f39332 | 20 | 40 | not used: an upright rifle run, no lean, no trailing hand |
| 2026-12-28 | wall-run (wall on the left), attempt B | tripo_text_to_motion | 01a2bd5a-ed83-7c64-a47b-d4f94354c5a2 | motion 01a2bd5b-12d2-72bc-a5b5-1e210a7e21c2 | 20 | 60 | kept: leaning crossover stride, left arm out to the wall. The right-wall clip is this one mirrored in code (no second purchase) |

Total for mantle and wall-run: **60 of 60 credits**, three text-to-motion tasks, all finished with status success. No
retarget was bought: the bare motion files (30-joint T-pose skeleton, no mesh) go through the engine's own humanoid
retarget with `assets/models/characters/motion_bone_map.tres`, so one take serves every skin.

Taken out again the same day (both files are in the history): a climb lasts 0.15 to 0.25 s and a wall-run is a run, so the
legs are now worked out from how the body moves (`AvatarPose._hang`, the sprint on the wall). They fit every height and
speed and never jump from one take to another.

## ARMS: the first-person glove and sleeve (cap 100 credits)

Picture route: four matching views reviewed by the lead, `g/concepts-hands/best-*.png` (back of the hand = front view,
palm = back view). Tripo's side convention was checked with its own free view generator first (task
01a2bdb8-e56e-7a83-a466-cf633aae3448, 0 credits): `left` has the front on the left of the picture = the little-finger
side, `right` = the thumb side. A dense mesh (face_limit 1,000,000, same price as 20,000): it is only the source that
is baked onto our own clean hand.

| Date | Asset | Tool | Task id | Model id | Credits | Running total | Kept |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-28 | glove and sleeve, geometry only (HD v3.5, standard) | tripo_multiview_to_model | 01a2bdba-cd74-72f4-a5ee-84da20304691 | 01a2bdbb-7d10-7160-981c-9ca39a4ad9b2 | 30 | 30 | kept: matches all four pictures; five separate fingers, seams, knuckle guard, strap and cloth folds are real geometry (looked at from 8 sides in clay before the next step) |
| 2026-12-28 | glove and sleeve, texture (4K detailed, delight, from the four pictures; no style image) | tripo_texture_model | 01a2bdbd-fc7c-72c1-a3c8-4400d2defea1 | 01a2bdbf-b443-7e5f-aabd-156258bafc12 | 20 | 50 | kept: stitching, weave, scuffs and the cuff stripe where the pictures have them, no light painted in |
| 2026-12-28 | glove and sleeve, roughness and metal maps | tripo_generate_pbr | 01a2bdc0-eefc-7d0d-ad28-349ae01d74cc | 01a2bdc1-9ddb-7235-844a-d8928b6eb86a | 5 | 55 | kept |

## ASTRA-MAPS: Freight & Sandgate Overhaul

2026-12-29. Limit 650 credits. Original picture concepts based on WINGSHOT key art. HD v3.5 standard geometry, then separate clay review, 2K de-lit texture and PBR. Costs use the documented rates. Reads and upload authorizations are counted below, without signed links or upload keys.

| Asset | Tripo operation | Task ID | Result ID | Credits | Running total | Status |
| --- | --- | --- | --- | ---: | ---: | --- |
| winch | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| winch | tripo_generate_multiview_images | 01a2bf64-138d-7621-bedd-b90281a0f30a | - | 0 | 0 | submit |
| winch | tripo_get_image_task | 01a2bf64-138d-7621-bedd-b90281a0f30a | - | 0 | 0 | submit |
| winch | tripo_get_image_task | 01a2bf64-138d-7621-bedd-b90281a0f30a | - | 0 | 0 | submit |
| winch | tripo_get_image_task | 01a2bf64-138d-7621-bedd-b90281a0f30a | - | 0 | 0 | success |
| winch | tripo_get_image_asset | - | 01a2bf64-765b-778f-aaee-1e7e7aab65e3 | 0 | 0 | ok |
| winch | tripo_get_image_asset | - | 01a2bf64-765c-737d-a59a-a92df2c38808 | 0 | 0 | ok |
| winch | tripo_get_image_asset | - | 01a2bf64-765c-7cf6-8cfd-d577dcfbf49c | 0 | 0 | ok |
| winch | tripo_get_image_asset | - | 01a2bf64-765d-7701-87e3-aea9554eb412 | 0 | 0 | ok |
| well | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| well | tripo_generate_multiview_images | 01a2bf64-9902-7586-9374-510f50a98c37 | - | 0 | 0 | submit |
| well | tripo_get_image_task | 01a2bf64-9902-7586-9374-510f50a98c37 | - | 0 | 0 | submit |
| well | tripo_get_image_task | 01a2bf64-9902-7586-9374-510f50a98c37 | - | 0 | 0 | submit |
| well | tripo_get_image_task | 01a2bf64-9902-7586-9374-510f50a98c37 | - | 0 | 0 | success |
| well | tripo_get_image_asset | - | 01a2bf64-f225-72cf-a830-e27db7ec0326 | 0 | 0 | ok |
| well | tripo_get_image_asset | - | 01a2bf64-f226-7169-933a-5a6d803f295e | 0 | 0 | ok |
| well | tripo_get_image_asset | - | 01a2bf64-f226-7e0e-bbcb-f09b31ed7e00 | 0 | 0 | ok |
| well | tripo_get_image_asset | - | 01a2bf64-f227-7b08-8078-ea6ceb28f53b | 0 | 0 | ok |
| tug | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| tug | tripo_generate_multiview_images | 01a2bf65-179f-7682-9538-d5b0ca4eded2 | - | 0 | 0 | submit |
| tug | tripo_get_image_task | 01a2bf65-179f-7682-9538-d5b0ca4eded2 | - | 0 | 0 | submit |
| tug | tripo_get_image_task | 01a2bf65-179f-7682-9538-d5b0ca4eded2 | - | 0 | 0 | submit |
| tug | tripo_get_image_task | 01a2bf65-179f-7682-9538-d5b0ca4eded2 | - | 0 | 0 | success |
| tug | tripo_get_image_asset | - | 01a2bf65-7633-7ba5-af5c-f0c1111d3fff | 0 | 0 | ok |
| tug | tripo_get_image_asset | - | 01a2bf65-7634-766c-a955-5ce271632dab | 0 | 0 | ok |
| tug | tripo_get_image_asset | - | 01a2bf65-7635-70cd-bbdf-b23c659c8fb3 | 0 | 0 | ok |
| tug | tripo_get_image_asset | - | 01a2bf65-7635-79ef-b8b8-dc30a7ed6497 | 0 | 0 | ok |
| dish | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| dish | tripo_generate_multiview_images | 01a2bf65-9887-7b07-a2a2-86f9b04d7ac6 | - | 0 | 0 | submit |
| dish | tripo_get_image_task | 01a2bf65-9887-7b07-a2a2-86f9b04d7ac6 | - | 0 | 0 | submit |
| dish | tripo_get_image_task | 01a2bf65-9887-7b07-a2a2-86f9b04d7ac6 | - | 0 | 0 | submit |
| dish | tripo_get_image_task | 01a2bf65-9887-7b07-a2a2-86f9b04d7ac6 | - | 0 | 0 | success |
| dish | tripo_get_image_asset | - | 01a2bf65-eb75-75c5-9453-cdfd3c8a6418 | 0 | 0 | ok |
| dish | tripo_get_image_asset | - | 01a2bf65-eb76-7500-bbff-11e3a1332600 | 0 | 0 | ok |
| dish | tripo_get_image_asset | - | 01a2bf65-eb77-7256-af16-090491693661 | 0 | 0 | ok |
| dish | tripo_get_image_asset | - | 01a2bf65-eb77-7e82-a7b6-6c987ea0de6f | 0 | 0 | ok |
| winch | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| winch | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| winch | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| winch | tripo_create_image_upload_grant | - | - | 0 | 0 | ok |
| winch | tripo_multiview_to_model | 01a2bf66-481e-7650-bd87-e41eac0b747f | - | 30 | 30 | submit |
| winch | tripo_get_model_task | 01a2bf66-481e-7650-bd87-e41eac0b747f | - | 0 | 30 | submit |
| winch | tripo_get_model_task | 01a2bf66-481e-7650-bd87-e41eac0b747f | - | 0 | 30 | submit |
| winch | tripo_get_model_task | 01a2bf66-481e-7650-bd87-e41eac0b747f | - | 0 | 30 | submit |
| winch | tripo_get_model_task | 01a2bf66-481e-7650-bd87-e41eac0b747f | 01a2bf67-8a0e-7b7c-91d0-12568234e4a2 | 0 | 30 | success |
| winch | tripo_export_model | 01a2bf67-8f4b-7389-86ad-2f467cced5ea | - | 0 | 30 | submit |
| winch | tripo_get_model_task | 01a2bf67-8f4b-7389-86ad-2f467cced5ea | - | 0 | 30 | submit |
| winch | tripo_get_model_task | 01a2bf67-8f4b-7389-86ad-2f467cced5ea | 01a2bf67-ada9-7880-81ac-1e039c33f8b5 | 0 | 30 | success |
| winch | tripo_get_model_export | - | 01a2bf67-ada9-7880-81ac-1e039c33f8b5 | 0 | 30 | ok |
| well | tripo_create_image_upload_grant | - | - | 0 | 30 | ok |
| well | tripo_create_image_upload_grant | - | - | 0 | 30 | ok |
| well | tripo_multiview_to_model | 01a2bf67-d358-7a4f-ad26-2b8b8a5a7970 | - | 30 | 60 | submit |
| well | tripo_get_model_task | 01a2bf67-d358-7a4f-ad26-2b8b8a5a7970 | - | 0 | 60 | submit |
| well | tripo_get_model_task | 01a2bf67-d358-7a4f-ad26-2b8b8a5a7970 | - | 0 | 60 | submit |
| well | tripo_get_model_task | 01a2bf67-d358-7a4f-ad26-2b8b8a5a7970 | 01a2bf68-951d-710e-978d-ccc82aec7e01 | 0 | 60 | success |
| well | tripo_export_model | 01a2bf68-c9b8-7a56-9834-64817a99b12e | - | 0 | 60 | submit |
| well | tripo_get_model_task | 01a2bf68-c9b8-7a56-9834-64817a99b12e | - | 0 | 60 | submit |
| well | tripo_get_model_task | 01a2bf68-c9b8-7a56-9834-64817a99b12e | 01a2bf68-ef4e-7e08-be03-e98a1cb73efe | 0 | 60 | success |
| well | tripo_get_model_export | - | 01a2bf68-ef4e-7e08-be03-e98a1cb73efe | 0 | 60 | ok |
| tug | tripo_create_image_upload_grant | - | - | 0 | 60 | ok |
| tug | tripo_create_image_upload_grant | - | - | 0 | 60 | ok |
| tug | tripo_create_image_upload_grant | - | - | 0 | 60 | ok |
| tug | tripo_create_image_upload_grant | - | - | 0 | 60 | ok |
| tug | tripo_multiview_to_model | 01a2bf69-1ed5-7b0d-99db-77fc51e9480f | - | 30 | 90 | submit |
| tug | tripo_get_model_task | 01a2bf69-1ed5-7b0d-99db-77fc51e9480f | - | 0 | 90 | submit |
| tug | tripo_get_model_task | 01a2bf69-1ed5-7b0d-99db-77fc51e9480f | - | 0 | 90 | submit |
| tug | tripo_get_model_task | 01a2bf69-1ed5-7b0d-99db-77fc51e9480f | 01a2bf69-ec33-76de-a823-4296f4152fa4 | 0 | 90 | success |
| tug | tripo_export_model | 01a2bf6a-1579-7d0d-a865-40cd11bde95d | - | 0 | 90 | submit |
| tug | tripo_get_model_task | 01a2bf6a-1579-7d0d-a865-40cd11bde95d | - | 0 | 90 | submit |
| tug | tripo_get_model_task | 01a2bf6a-1579-7d0d-a865-40cd11bde95d | 01a2bf6a-3ab4-78e2-9c8c-705861c40788 | 0 | 90 | success |
| tug | tripo_get_model_export | - | 01a2bf6a-3ab4-78e2-9c8c-705861c40788 | 0 | 90 | ok |
| dish | tripo_create_image_upload_grant | - | - | 0 | 90 | ok |
| dish | tripo_create_image_upload_grant | - | - | 0 | 90 | ok |
| dish | tripo_create_image_upload_grant | - | - | 0 | 90 | ok |
| dish | tripo_multiview_to_model | 01a2bf6a-63c7-7b5d-addc-6a7d4de7610c | - | 30 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6a-63c7-7b5d-addc-6a7d4de7610c | - | 0 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6a-63c7-7b5d-addc-6a7d4de7610c | - | 0 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6a-63c7-7b5d-addc-6a7d4de7610c | 01a2bf6b-5a1c-7a9f-adb6-995cb0650bd1 | 0 | 120 | success |
| dish | tripo_export_model | 01a2bf6b-5ea1-7eda-8561-638fba5992d9 | - | 0 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6b-5ea1-7eda-8561-638fba5992d9 | - | 0 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6b-5ea1-7eda-8561-638fba5992d9 | - | 0 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6b-5ea1-7eda-8561-638fba5992d9 | - | 0 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6b-5ea1-7eda-8561-638fba5992d9 | - | 0 | 120 | submit |
| dish | tripo_get_model_task | 01a2bf6b-5ea1-7eda-8561-638fba5992d9 | 01a2bf6b-b8f1-7742-8360-72dfed6a7a69 | 0 | 120 | success |
| dish | tripo_get_model_export | - | 01a2bf6b-b8f1-7742-8360-72dfed6a7a69 | 0 | 120 | ok |
| winch | tripo_texture_model | 01a2bf6b-fdf7-758a-b59b-926657e8ec56 | - | 10 | 130 | submit |
| winch | tripo_get_model_task | 01a2bf6b-fdf7-758a-b59b-926657e8ec56 | - | 0 | 130 | submit |
| winch | tripo_get_model_task | 01a2bf6b-fdf7-758a-b59b-926657e8ec56 | - | 0 | 130 | submit |
| winch | tripo_get_model_task | 01a2bf6b-fdf7-758a-b59b-926657e8ec56 | - | 0 | 130 | submit |
| winch | tripo_get_model_task | 01a2bf6b-fdf7-758a-b59b-926657e8ec56 | - | 0 | 130 | submit |
| winch | tripo_get_model_task | 01a2bf6b-fdf7-758a-b59b-926657e8ec56 | 01a2bf6c-ea2b-7c11-8d6c-bf9fa2a50c29 | 0 | 130 | success |
| winch | tripo_generate_pbr | 01a2bf6c-f63a-7b13-b6f3-e205a37a7e4e | - | 5 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6c-f63a-7b13-b6f3-e205a37a7e4e | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6c-f63a-7b13-b6f3-e205a37a7e4e | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6c-f63a-7b13-b6f3-e205a37a7e4e | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6c-f63a-7b13-b6f3-e205a37a7e4e | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6c-f63a-7b13-b6f3-e205a37a7e4e | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6c-f63a-7b13-b6f3-e205a37a7e4e | 01a2bf6d-ee0c-76a9-a9a3-d09553c2c0c9 | 0 | 135 | success |
| winch | tripo_export_model | 01a2bf6e-1f90-7934-b425-bce95584860c | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6e-1f90-7934-b425-bce95584860c | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6e-1f90-7934-b425-bce95584860c | - | 0 | 135 | submit |
| winch | tripo_get_model_task | 01a2bf6e-1f90-7934-b425-bce95584860c | 01a2bf6e-480c-7d04-9873-363ee5b359b3 | 0 | 135 | success |
| winch | tripo_get_model_export | - | 01a2bf6e-480c-7d04-9873-363ee5b359b3 | 0 | 135 | ok |
| well | tripo_texture_model | 01a2bf6e-616f-7db6-9fae-615ebf1d4f57 | - | 10 | 145 | submit |
| well | tripo_get_model_task | 01a2bf6e-616f-7db6-9fae-615ebf1d4f57 | - | 0 | 145 | submit |
| well | tripo_get_model_task | 01a2bf6e-616f-7db6-9fae-615ebf1d4f57 | - | 0 | 145 | submit |
| well | tripo_get_model_task | 01a2bf6e-616f-7db6-9fae-615ebf1d4f57 | - | 0 | 145 | submit |
| well | tripo_get_model_task | 01a2bf6e-616f-7db6-9fae-615ebf1d4f57 | 01a2bf6f-0ac1-70c1-b993-02a799caa47a | 0 | 145 | success |
| well | tripo_generate_pbr | 01a2bf6f-27f1-7118-a925-e5f780170f09 | - | 5 | 150 | submit |
| well | tripo_get_model_task | 01a2bf6f-27f1-7118-a925-e5f780170f09 | - | 0 | 150 | submit |
| well | tripo_get_model_task | 01a2bf6f-27f1-7118-a925-e5f780170f09 | - | 0 | 150 | submit |
| well | tripo_get_model_task | 01a2bf6f-27f1-7118-a925-e5f780170f09 | 01a2bf6f-b729-7b06-8e96-172866c0fb6b | 0 | 150 | success |
| well | tripo_export_model | 01a2bf6f-bd0b-78c4-8fef-92abe91624e1 | - | 0 | 150 | submit |
| well | tripo_get_model_task | 01a2bf6f-bd0b-78c4-8fef-92abe91624e1 | 01a2bf6f-d02e-73a8-9890-750894879297 | 0 | 150 | success |
| well | tripo_get_model_export | - | 01a2bf6f-d02e-73a8-9890-750894879297 | 0 | 150 | ok |
| tug | tripo_texture_model | 01a2bf6f-ec99-7001-9278-608c2a12ca4a | - | 10 | 160 | submit |
| tug | tripo_get_model_task | 01a2bf6f-ec99-7001-9278-608c2a12ca4a | - | 0 | 160 | submit |
| tug | tripo_get_model_task | 01a2bf6f-ec99-7001-9278-608c2a12ca4a | - | 0 | 160 | submit |
| tug | tripo_get_model_task | 01a2bf6f-ec99-7001-9278-608c2a12ca4a | 01a2bf70-714e-7377-99b2-129444ca02fe | 0 | 160 | success |
| tug | tripo_generate_pbr | 01a2bf70-8183-732b-b249-c9e9855cb677 | - | 5 | 165 | submit |
| tug | tripo_get_model_task | 01a2bf70-8183-732b-b249-c9e9855cb677 | - | 0 | 165 | submit |
| tug | tripo_get_model_task | 01a2bf70-8183-732b-b249-c9e9855cb677 | - | 0 | 165 | submit |
| tug | tripo_get_model_task | 01a2bf70-8183-732b-b249-c9e9855cb677 | - | 0 | 165 | submit |
| tug | tripo_get_model_task | 01a2bf70-8183-732b-b249-c9e9855cb677 | - | 0 | 165 | submit |
| tug | tripo_get_model_task | 01a2bf70-8183-732b-b249-c9e9855cb677 | 01a2bf71-5642-74ac-ab87-c8a1a1dfd3bd | 0 | 165 | success |
| tug | tripo_export_model | 01a2bf71-78ba-7f41-9edf-b68285580ea5 | - | 0 | 165 | submit |
| tug | tripo_get_model_task | 01a2bf71-78ba-7f41-9edf-b68285580ea5 | - | 0 | 165 | submit |
| tug | tripo_get_model_task | 01a2bf71-78ba-7f41-9edf-b68285580ea5 | 01a2bf71-90dc-776f-adab-49544ad6126a | 0 | 165 | success |
| tug | tripo_get_model_export | - | 01a2bf71-90dc-776f-adab-49544ad6126a | 0 | 165 | ok |
| dish | tripo_create_image_upload_grant (front, left, back) | - | - | 0 | 165 | ok |
| dish | tripo_texture_model | 01a2bf78-9bc6-72bf-8524-f6d1e17f5d74 | 01a2bf79-655e-7b06-8fd4-e968da99e903 | 10 | 175 | success |
| dish | tripo_generate_pbr | 01a2bf7a-3a93-7cb6-890b-b8766a3ceaa4 | - | 5 | 180 | submit |
| dish | tripo_get_model_task | 01a2bf7a-3a93-7cb6-890b-b8766a3ceaa4 | - | 0 | 180 | submit |
| dish | tripo_get_model_task_progress | 01a2bf7a-3a93-7cb6-890b-b8766a3ceaa4 | - | 0 | 180 | success |
| dish | tripo_get_model_task | 01a2bf7a-3a93-7cb6-890b-b8766a3ceaa4 | 01a2bf7b-1c87-792e-ba5c-595094a77445 | 0 | 180 | success |
| dish | tripo_export_model | 01a2bf7d-9cea-78d0-81a6-4e3f50f4306a | 01a2bf7d-9d00-7e50-b885-d0697adf3646 | 0 | 180 | success |
| dish | tripo_get_model_export | - | 01a2bf7d-9d00-7e50-b885-d0697adf3646 | 0 | 180 | ok |

## CHARS: falls and hits (cap 180 credits, motion only)

In place of ready-made falls: the free libraries have one fall backwards (`Death01`), the presets none that is shot from a
given side. Each take is one person, one action, no props, `tripo_text_to_motion` (20), read by `AvatarAnims.FALLS` as
joints that the ragdoll follows, so one take serves every skin, and seen in a mirror it is a second one.
Judged on our body with the rifle in hand (`scripts/chars/dev/move_strips.tscn -- --only death_`), kept only if it is better than
the fall by weight alone.

| Date | Clip | Tool | Task id | Asset id | Credits | Running total | Kept |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-28 | shot in the back, falls forward (2.5 s) | tripo_text_to_motion | 01a2be59-daf5-7b48-88f6-942faa765514 | motion 01a2be59-f481-750f-8712-861bd91f2ba9 | 20 | 20 | kept: plunges onto hands and chest (shot in the back), and the whole take, faster, for a shot in the stomach: doubles over, staggers, goes down. It stands folded for half a second in the middle, which is cut for the first |
| 2026-12-28 | shot from the side, spins and falls on the other side (2 s) | tripo_text_to_motion | 01a2be5b-8677-75a8-b138-694f63da7660 | motion 01a2be5b-9d67-7f28-90b5-505db5e9c4da | 20 | 40 | kept: twists, goes down on a knee, crashes on the shoulder. It falls the way it first faced (a quarter turn too far), which is turned back while it plays; by weight alone the body sank into a ball in 0.35 s |
| 2026-12-28 | shot in the head, drops where it stands (1.5 s) | tripo_text_to_motion | 01a2be64-226d-75c7-a553-31dbc7aa5582 | motion 01a2be64-32f1-7e12-9c9f-77f5b5fac311 | 20 | 60 | kept: the knees fold under a back that is still upright, then the body goes down on its face. Used for every shot in the head at a stand or a walk, and for fire. The free backward fall braces itself for 0.3 s, which a dead head cannot |
| 2026-12-28 | shot at a sprint, pitches forward and tumbles over (2 s) | tripo_text_to_motion | 01a2be6f-cbc2-760e-a21c-920d87b53abe | motion 01a2be6f-e06d-7313-9904-7bf9b1a558c9 | 20 | 80 | thrown away: it neither runs nor tumbles, it goes down on knees and chest like the first one, which a runner already uses with his own speed added |

## ASTRA-ARMS: Butterfly Knife, Attachments & Supply Case

2026-12-29 · **0 of 350 credits spent.** No Tripo calls, task IDs or model IDs.
The first-person mechanism, fitted rail and magazine modules, and lettered case with a hinged lid
use the hard-surface route in the game-assets guide. Inspected untextured Blender clay renders for
all five shapes before baking their materials with ASTRA. The three blade finishes share one pin layout.

## CHARS: walking, running and crouching (cap 700 credits, motion only)

One `tripo_text_to_motion` at a time (20 by the rate table; Tripo's tools show no actual charge). Each take was looked at on Veto and measured: how
far the feet slide, how high the heels come, how level the hips stay. Compared with the free libraries: Quaternius 1 and 2 (the runs only go
ahead) and Mesh2Motion (CC0, 250 clips: bouncy jogs, side steps and back steps that slide). Kept from those: the stance, the
crouch and the free arms of a sprint, all from `moves_ual1.glb`, which was here already.

The kept stretches are in one file, `assets/models/characters/moves_tripo.glb` (with `motion_bone_map.tres`), and are fitted to each other when the
game loads (`AvatarAnims._gait`). The jump in it is a stretch of 0.5 to 1.967 s of an older take (motion 01a2ba4b-cfd5-780b-b088-0c01254f7857,
"Jump and Tuck Knees", 2026-12-28), downloaded again for nothing. That take came from `clips.glb`, which nothing uses any more and is gone.

| Date | Clip | Tool | Task id | Asset id | Credits | Running total | Kept |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-29 | runf1: run ahead, 4 s along an 18 m path | tripo_text_to_motion | 01a2c17d-58f8-7a66-ba42-a24351e40684 | motion 01a2c17d-6de4-7ab4-88e6-bab98956337e | 20 | 20 | not used: speeds up all the way, heels high |
| 2026-12-29 | runf2: run ahead, 4 s along 17 m | tripo_text_to_motion | 01a2c17d-d89e-7409-bcc7-5d1bc5548cf8 | motion 01a2c17d-ece6-750c-acf4-11e2e271d444 | 20 | 40 | not used: steps too quick and short |
| 2026-12-29 | runb1: run backwards, two parts, path to the back | tripo_text_to_motion | 01a2c17e-5842-7400-a6cb-cc38b2cfb1c6 | motion 01a2c17e-73f3-7c73-b73c-cd58d5162319 | 20 | 60 | **kept, the run ahead** (`run`, 2.867 to 3.517 s): it turned round and ran, low heels, level hips |
| 2026-12-29 | runf3: run ahead, 8 s along 35 m | tripo_text_to_motion | 01a2c17e-927c-7262-8e5f-197b7ea4270f | motion 01a2c17e-a958-7855-bd04-654a9c960f80 | 20 | 80 | not used: became an aimed side run |
| 2026-12-29 | runb2: run backwards, two parts | tripo_text_to_motion | 01a2c17e-e829-780f-8110-b4e75717598c | motion 01a2c17f-0355-73ea-a7a7-f246a3f2af3a | 20 | 100 | not used: also turned round; the second best run |
| 2026-12-29 | runf4: run ahead, 5 s, no path | tripo_text_to_motion | 01a2c17f-7cb7-7c5c-9a99-14f073aeab68 | motion 01a2c17f-8fbc-7ab0-91c2-34dcaf4ad58c | 20 | 120 | not used: one good stride, then it stops |
| 2026-12-29 | runb3: run backwards, 5 s, no path | tripo_text_to_motion | 01a2c17f-a533-771d-877e-8bab3b19721f | motion 01a2c17f-bc82-7aca-b360-f0ab83115621 | 20 | 140 | not used: goes back, short steps |
| 2026-12-29 | strafe1: side run, 5 s | tripo_text_to_motion | 01a2c180-288a-7817-99a8-9a20971c8e9d | motion 01a2c180-3dc4-7ddb-b927-f646851163ff | 20 | 160 | not used: a gallop with the legs far apart |
| 2026-12-29 | sprint1: sprint, 4 s along 24 m | tripo_text_to_motion | 01a2c180-6037-7ecf-9f47-a497b897a0f7 | motion 01a2c180-7416-7087-9381-0bebc5aeb0c9 | 20 | 180 | not used: glides along without steps |
| 2026-12-29 | crouf1: crouched walk ahead, 5 s | tripo_text_to_motion | 01a2c180-aab6-7470-9452-b010de355c3d | motion 01a2c180-ba3a-7208-905e-d9f6ed5f5aa2 | 20 | 200 | not used: good and low; the second best |
| 2026-12-29 | sprint2: sprint, 4 s, no path | tripo_text_to_motion | 01a2c180-ec42-7b68-b338-743ff4c2df5f | motion 01a2c180-fabd-7b90-9d6f-5732ab76954c | 20 | 220 | **kept, the walk ahead and the aimed one** (`jog`, 1.15 to 1.85 s): a low jog of 2.8 m/s |
| 2026-12-29 | crour1: crouched run ahead, 5 s | tripo_text_to_motion | 01a2c181-29a0-70f3-bff7-56697afde135 | motion 01a2c181-3527-7f15-8fbd-8b367de18863 | 20 | 240 | **kept, crouched ahead** (`crouch`, 2.083 to 2.917 s) |
| 2026-12-29 | sprint3: sprint, 4 s along 20 m | tripo_text_to_motion | 01a2c181-6b26-79a9-af63-23bb6cbfafc7 | motion 01a2c181-7a69-75b0-b9a2-d84a1d7fa81c | 20 | 260 | **kept, the sprint** (`sprint`, 1.3 to 1.8 s): 6 to 6.6 m/s |
| 2026-12-29 | crous1: crouched side step, 5 s | tripo_text_to_motion | 01a2c181-b37c-7d00-b447-10a86ddb7a2f | motion 01a2c181-c345-7b1a-b57a-b1471486c50a | 20 | 280 | not used: 0.5 m/s, far too slow |
| 2026-12-29 | croub1: crouched, backwards, 5 s | tripo_text_to_motion | 01a2c182-08a0-7aec-bfd8-ccd503ff7a24 | motion 01a2c182-1a9f-7613-9bad-9fb7abff9fed | 20 | 300 | not used: 1.0 m/s, too slow |
| 2026-12-29 | crour2: crouched run ahead, 4 s along 12 m | tripo_text_to_motion | 01a2c183-b227-71b6-ad15-491f740910da | motion 01a2c183-c6ee-7ef1-8f0e-fd21614c6847 | 20 | 320 | not used: hardly crouched |
| 2026-12-29 | crous2: crouched side run, 5 s | tripo_text_to_motion | 01a2c183-d85f-7a02-8b82-7fc44f1067dc | motion 01a2c183-e382-79b8-aaa1-a4ad8552bcf4 | 20 | 340 | not used: a half crouched shuffle, 1.6 m/s |
| 2026-12-29 | strafe2: side run, 5 s | tripo_text_to_motion | 01a2c184-1542-753e-b636-8118072280d1 | motion 01a2c184-356c-780d-96be-592c4346f752 | 20 | 360 | not used: stops and stands |
| 2026-12-29 | croub2: crouched, backwards, 5 s | tripo_text_to_motion | 01a2c184-5dd6-70f7-ba64-62d64f895b2c | motion 01a2c184-7796-7518-b605-b138de6d7c78 | 20 | 380 | not used: 1.0 m/s, too slow |
| 2026-12-29 | slide1: sprint into a slide, 4 s | tripo_text_to_motion | 01a2c184-a7ed-7dd6-8302-feb57d0344b8 | motion 01a2c184-beb8-7bb5-a26b-64ca6fa66ecc | 20 | 400 | not used: never goes down |
| 2026-12-29 | jump1: jump from a run, 4 s | tripo_text_to_motion | 01a2c184-dab2-7a03-9f7e-4c1d636f27d5 | motion 01a2c184-f62f-7a39-bde3-4001bfbb27d0 | 20 | 420 | not used: a skip that hardly leaves the ground |
| 2026-12-29 | slide2: slide, 3 s | tripo_text_to_motion | 01a2c188-6852-7e9b-8fd9-9879a2d944d8 | motion 01a2c188-8573-7409-88ad-88542464c29b | 20 | 440 | not used: the hips never get under 0.8 m |
| 2026-12-29 | idle1: stands with a rifle, 6 s | tripo_text_to_motion | 01a2c188-90f1-70f3-9bb5-2e2080c7678a | motion 01a2c188-b78e-7d80-9468-9fe3f5bbab5d | 20 | 460 | not used: a deep wide lunge |
| 2026-12-29 | cidle1: crouches with a rifle, 6 s | tripo_text_to_motion | 01a2c188-eb41-7479-98c2-7eb7bd3a349b | motion 01a2c188-f61e-7452-9fc0-01275001b014 | 20 | 480 | not used: hunched over both knees |
| 2026-12-29 | strafe3: side run, upright, 5 s | tripo_text_to_motion | 01a2c18a-42f8-7907-b209-78d8ae5604b0 | motion 01a2c18a-52b1-79b6-998c-bcdfe657ec22 | 20 | 500 | **kept, every step to a side** (`side`, 1.25 to 1.95 s), in a mirror for the right |
| 2026-12-29 | runb4: run backwards, upright, 5 s | tripo_text_to_motion | 01a2c18a-6581-7071-ad6a-c2823f48e1a5 | motion 01a2c18a-797c-7c7b-8cd2-aae2c490dfda | 20 | 520 | **kept, every step back** (`back`, 2.467 to 3.117 s): 2.9 m/s, strides of 1.9 m |
| 2026-12-29 | strafe4: side run with the hips turned, 5 s | tripo_text_to_motion | 01a2c18a-96c7-7351-884b-d5e938eb9231 | motion 01a2c18a-ac40-7e13-90af-64406780284e | 20 | 540 | not used: good at 3.1 m/s; `strafe3` fitted to the speed looked the same |

Total: **540 of 700 credits**, 27 tasks, all finished with status success. Tripo makes no slide along the ground, so the slide is set by hand
(`AvatarAnims.SLID`).
